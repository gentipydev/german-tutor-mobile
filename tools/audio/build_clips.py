#!/usr/bin/env python3
"""Builds the clips the app plays from their WAV masters.

audio_masters/ holds every recorded line as a WAV (mono 16-bit; the tutors'
at 24 kHz, the lip-sync demo's Lingua Libre words at 44.1 or 48 kHz). They are
the source of truth; the app doesn't bundle them. For each master this writes,
at the same path under assets/audio/:

- NAME.m4a: AAC-LC, mono, at the master's own sample rate, 64 kbps CBR,
  encoded by Apple's AAC encoder through ffmpeg (`aac_at`). Its edit list
  starts the clip at the master's first sample, past the encoder's priming
  (2112 samples), and ends it at the master's last, so a player's position 0
  is the master's sample 0 and its length is the master's to the sample.
- NAME.frames: what the mouth follows, worked out from the master by the
  app's own Dart (tools/audio/clip_frames.dart, lib/live/clip_frames.dart):
  VoiceClip's frames for a tutor's line, the LoudnessEnvelope for the demo's
  words (the masters at the top of audio_masters/).

Run from german-tutor-mobile/ (it needs ffmpeg with `aac_at`, i.e. on a Mac,
and Flutter's `dart`):

    python3 tools/audio/build_clips.py              # every master
    python3 tools/audio/build_clips.py PATH...      # these masters, or folders
    python3 tools/audio/build_clips.py --check      # change nothing: rebuild
                                                    # in a temp folder and
                                                    # compare with assets/audio/

Building everything also removes clips and frames whose master is gone, and
refuses to run while a WAV is left in assets/audio/. The output is the same
bytes for the same master, so a rebuild changes only what changed.

Why these settings (2026-12-16, tools in ~/tools/audio_compress_session): at
64 kbps Apple's encoder scored WB-PESQ 4.44 on ten lines of both tutors, where
ffmpeg's own AAC scored 4.29 and reached only 4.33 at 128 kbps; `aac_at`
gives no more than 64 kbps for 24 kHz mono anyway. ffmpeg's `aac_at` gives
the last packets of an input that doesn't end on a whole AAC frame odd
lengths (471, then 1024 samples: not what a decoder outputs), so the input is
padded with silence to whole frames and the edit list then cut back to the
master's length here.
"""

from __future__ import annotations

import argparse
import filecmp
import shutil
import struct
import subprocess
import sys
import tempfile
import wave
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

APP = Path(__file__).resolve().parents[2]
MASTERS = APP / "audio_masters"
CLIPS = APP / "assets" / "audio"

ENCODER = "aac_at"
BITRATE = "64k"
FRAME = 1024  # samples in an AAC-LC frame
PRIMING = 2112  # Apple's AAC encoder's start-up samples


def kind_of(rel: Path) -> str:
    """A tutor's line ('voice', in a folder) or one of the lip-sync demo's
    words ('envelope', at the top of audio_masters/)."""
    return "envelope" if len(rel.parts) == 1 else "voice"


def master_shape(path: Path) -> tuple[int, int]:
    """The sample rate and length in samples of a mono 16-bit WAV master."""
    with wave.open(str(path)) as w:
        if w.getnchannels() != 1 or w.getsampwidth() != 2:
            raise SystemExit(f"{path}: a master is a mono 16-bit WAV")
        return w.getframerate(), w.getnframes()


# --- the MP4 boxes the edit list lives in -----------------------------------

_CONTAINERS = {b"moov", b"trak", b"mdia", b"minf", b"stbl", b"edts"}


def _boxes(data: bytes | bytearray, start: int = 0, end: int | None = None,
           path: tuple[bytes, ...] = ()):
    """Every box under [start, end): (path, offset of its body, its end)."""
    end = len(data) if end is None else end
    at = start
    while at + 8 <= end:
        size, kind = struct.unpack(">I4s", data[at:at + 8])
        head = 8
        if size == 1:
            size = struct.unpack(">Q", data[at + 8:at + 16])[0]
            head = 16
        elif size == 0:
            size = end - at
        if size < head:
            raise ValueError("broken MP4 box")
        here = path + (kind,)
        yield here, at + head, at + size
        if kind in _CONTAINERS:
            yield from _boxes(data, at + head, at + size, here)
        at += size


def _box(data, *path: bytes) -> tuple[int, int]:
    found = [(body, end) for p, body, end in _boxes(data) if p == path]
    if len(found) != 1:
        raise ValueError(f"expected one {'/'.join(p.decode() for p in path)}")
    return found[0]


def timing(data: bytes | bytearray) -> dict:
    """What an m4a says about its time: the movie's and the media's
    timescale and length, the edit list, and the sample durations."""
    mvhd, _ = _box(data, b"moov", b"mvhd")
    tkhd, _ = _box(data, b"moov", b"trak", b"tkhd")
    mdhd, _ = _box(data, b"moov", b"trak", b"mdia", b"mdhd")
    elst, _ = _box(data, b"moov", b"trak", b"edts", b"elst")
    stts, _ = _box(data, b"moov", b"trak", b"mdia", b"minf", b"stbl", b"stts")

    def versioned(body: int, v0: str, v1: str, skip0: int, skip1: int):
        if data[body] == 0:
            return struct.unpack_from(v0, data, body + skip0)
        return struct.unpack_from(v1, data, body + skip1)

    movie_scale, movie_length = versioned(mvhd, ">II", ">IQ", 12, 20)
    (track_length,) = versioned(tkhd, ">I", ">Q", 20, 28)
    media_scale, media_length = versioned(mdhd, ">II", ">IQ", 12, 20)
    (count,) = struct.unpack_from(">I", data, elst + 4)
    edits = []
    for i in range(count):
        if data[elst] == 0:
            edits.append(struct.unpack_from(">Ii", data, elst + 8 + 12 * i))
        else:
            edits.append(struct.unpack_from(">Qq", data, elst + 8 + 20 * i))
    (runs,) = struct.unpack_from(">I", data, stts + 4)
    durations = [struct.unpack_from(">II", data, stts + 8 + 8 * i) for i in range(runs)]
    return dict(movie_scale=movie_scale, movie_length=movie_length,
                track_length=track_length, media_scale=media_scale,
                media_length=media_length, edits=edits, durations=durations)


def cut_to(path: Path, samples: int, rate: int) -> None:
    """Ends [path]'s presentation at the master's last sample: the edit
    list's segment, the track's and the movie's length become [samples] (all
    in the master's timescale)."""
    data = bytearray(path.read_bytes())
    t = timing(data)
    if t["movie_scale"] != rate or t["media_scale"] != rate:
        raise ValueError(f"{path}: timescale {t['movie_scale']}/{t['media_scale']}, not {rate}")
    if len(t["edits"]) != 1 or t["edits"][0][1] != PRIMING:
        raise ValueError(f"{path}: edit list {t['edits']}, expected one starting at {PRIMING}")
    if any(d != FRAME for _, d in t["durations"]):
        raise ValueError(f"{path}: packets of {t['durations']}, expected {FRAME} each")
    if PRIMING + samples > t["media_length"]:
        raise ValueError(f"{path}: {t['media_length']} samples can't hold the master")

    def put(body: int, v0: str, v1: str, skip0: int, skip1: int, value: int):
        if data[body] == 0:
            struct.pack_into(v0, data, body + skip0, value)
        else:
            struct.pack_into(v1, data, body + skip1, value)

    put(_box(data, b"moov", b"mvhd")[0], ">I", ">Q", 16, 24, samples)
    put(_box(data, b"moov", b"trak", b"tkhd")[0], ">I", ">Q", 20, 28, samples)
    elst = _box(data, b"moov", b"trak", b"edts", b"elst")[0]
    put(elst, ">I", ">Q", 8, 8, samples)
    path.write_bytes(bytes(data))


# --- building ----------------------------------------------------------------

def encode(master: Path, out: Path) -> None:
    rate, samples = master_shape(master)
    whole = -(-samples // FRAME) * FRAME
    out.parent.mkdir(parents=True, exist_ok=True)
    part = out.with_name(out.stem + ".part.m4a")
    subprocess.run(
        ["ffmpeg", "-v", "error", "-nostdin", "-y", "-i", str(master),
         "-af", f"apad=whole_len={whole}", "-c:a", ENCODER, "-b:a", BITRATE,
         "-aac_at_mode", "cbr", "-ac", "1", "-ar", str(rate),
         "-movie_timescale", str(rate), "-map_metadata", "-1",
         "-fflags", "+bitexact", "-flags:a", "+bitexact", str(part)],
        check=True,
    )
    cut_to(part, samples, rate)
    part.replace(out)


def frames(jobs: list[tuple[str, Path, Path]]) -> None:
    """Writes each job's frames file (kind, master, out) with the app's Dart."""
    if not jobs:
        return
    lines = "".join(f"{k}\t{m}\t{o}\n" for k, m, o in jobs)
    subprocess.run(["dart", "run", "tools/audio/clip_frames.dart"], input=lines.encode(),
                   cwd=APP, check=True, stdout=subprocess.DEVNULL)


def masters_in(paths: list[str]) -> list[Path]:
    if not paths:
        return sorted(MASTERS.rglob("*.wav"))
    found: list[Path] = []
    for p in paths:
        path = Path(p).resolve()
        if path.is_dir():
            found += sorted(path.rglob("*.wav"))
        elif path.suffix == ".wav" and path.exists():
            found.append(path)
        else:
            raise SystemExit(f"{p}: not a master or a folder of them")
        if MASTERS.resolve() not in path.parents and path != MASTERS.resolve():
            raise SystemExit(f"{p}: not under {MASTERS}")
    return found


def build(masters: list[Path], into: Path) -> None:
    def one(master: Path) -> tuple[str, Path, Path]:
        rel = master.resolve().relative_to(MASTERS.resolve())
        encode(master, into / rel.with_suffix(".m4a"))
        return kind_of(rel), master, into / rel.with_suffix(".frames")

    with ThreadPoolExecutor(max_workers=4) as pool:
        jobs = list(pool.map(one, masters))
    frames(jobs)


def outputs(root: Path) -> set[Path]:
    return {p.relative_to(root) for p in root.rglob("*")
            if p.suffix in (".m4a", ".frames")}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("paths", nargs="*", help="masters, or folders of them")
    parser.add_argument("--check", action="store_true",
                        help="rebuild in a temp folder and compare; change nothing")
    args = parser.parse_args()
    if shutil.which("ffmpeg") is None or shutil.which("dart") is None:
        raise SystemExit("needs ffmpeg and dart on PATH")
    encoders = subprocess.run(["ffmpeg", "-hide_banner", "-encoders"],
                              capture_output=True, text=True).stdout
    if f" {ENCODER} " not in encoders:
        raise SystemExit(f"this ffmpeg has no {ENCODER} (Apple's AAC encoder, on a Mac)")
    left = sorted(CLIPS.rglob("*.wav"))
    if left:
        raise SystemExit("WAVs in assets/audio/ (masters go to audio_masters/):\n  "
                         + "\n  ".join(str(p.relative_to(APP)) for p in left))
    masters = masters_in(args.paths)
    if not masters:
        raise SystemExit(f"no masters in {MASTERS}")
    everything = not args.paths
    expected = {m.resolve().relative_to(MASTERS.resolve()).with_suffix(s)
                for m in masters for s in (".m4a", ".frames")}

    if args.check:
        with tempfile.TemporaryDirectory() as tmp:
            build(masters, Path(tmp))
            differ = sorted(str(rel) for rel in expected
                            if not (CLIPS / rel).exists()
                            or not filecmp.cmp(Path(tmp) / rel, CLIPS / rel, shallow=False))
        stale = sorted(map(str, outputs(CLIPS) - expected)) if everything else []
        for rel in differ:
            print(f"out of date: assets/audio/{rel}")
        for rel in stale:
            print(f"no master:   assets/audio/{rel}")
        print(f"{len(masters)} masters checked: "
              + ("all clips up to date" if not differ and not stale else "rebuild"))
        sys.exit(1 if differ or stale else 0)

    build(masters, CLIPS)
    if everything:
        for rel in sorted(outputs(CLIPS) - expected):
            (CLIPS / rel).unlink()
            print(f"removed assets/audio/{rel} (no master)")
    wav = sum(m.stat().st_size for m in masters)
    m4a = sum((CLIPS / r).stat().st_size for r in expected if r.suffix == ".m4a")
    fr = sum((CLIPS / r).stat().st_size for r in expected if r.suffix == ".frames")
    print(f"{len(masters)} clips: masters {wav / 1e6:.1f} MB -> "
          f"m4a {m4a / 1e6:.2f} MB + frames {fr / 1e6:.2f} MB")


if __name__ == "__main__":
    main()

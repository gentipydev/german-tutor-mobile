#!/usr/bin/env python3
"""Builds the clips the app plays from their WAV masters.

audio_masters/ holds every recorded line as a WAV (mono 16-bit; the tutors'
at 24 kHz, the lip-sync demo's Lingua Libre words at 44.1 or 48 kHz). They are
the source of truth; the app doesn't bundle them. For each master this writes,
at the same path under assets/audio/:

- NAME.m4a: AAC-LC, mono, at the master's own sample rate, 64 kbps CBR,
  encoded by Apple's AAC encoder through ffmpeg (`aac_at`). Its edit list
  starts the clip at the master's first sample and ends it at its last, so a
  player's position 0 is the master's sample 0 and its length is the
  master's to the sample. And the AAC ends exactly there: the master goes in
  after k samples of silence (0 to 1023), so that the encoder's priming
  (2112 samples), that silence and the master fill whole AAC frames, and the
  encoder's last packet, all of it past the end, is dropped; the edit list
  skips the priming and the silence.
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

The course's units (audio_masters/units/<tutor>/<topic>/, 2026-12-17,
german-tutor-backend/scripts/record_units.py) are built the same way, with
two differences: a word (w_*) is only heard, never spoken by the tutor's
face, so it ships without frames (they'd add about 60 % to its size); and
each tutor's folder gets an index.json, what the app reads to know which
clips it has (UnitClips): every clip's length in ms and, for a line (l_*),
when each word of it as shown starts (its master's <name>.words.json, which
the recorder writes from the take's aligned word times).

What the pages of "Termin üben" say (audio_masters/appointments/,
german-tutor-backend/scripts/record_appointments.py) is only heard, too, so it
ships without frames, in a folder of its own with an index.json of every clip's
length (AppointmentClips). Each sentence is there once, whoever says it, and its
name is made of the sentence: one that is changed has no clip until it is
recorded again.

Building everything also removes clips and frames whose master is gone, and
refuses to run while a WAV is left in assets/audio/. The output is the same
bytes for the same master, so a rebuild changes only what changed.

audio_masters/_retired/ holds the masters of lines the app no longer says
(the warm-up's opening and start lines, 2026-12-17), kept in case a line
comes back: nothing in it is built, whether everything is built or a path
in it is named. To bring a line back, move its master out of there.

Why these settings (2026-12-16, tools in ~/tools/audio_compress_session): at
64 kbps Apple's encoder scored WB-PESQ 4.44 on ten lines of both tutors, where
ffmpeg's own AAC scored 4.29 and reached only 4.33 at 128 kbps; `aac_at`
gives no more than 64 kbps for 24 kHz mono anyway. ffmpeg's `aac_at` gives
the last packets of an input that doesn't end on a whole AAC frame odd
lengths (471, then 1024 samples: not what a decoder outputs), so the input is
padded with silence to whole frames, and the edit list and the packets are
then set here.

Why nothing may follow the clip's end in the AAC: Android's MediaPlayer
(audioplayers' player there) cuts what the edit list leaves after the end by
holding that many samples back until the stream ends, and stamps what it
plays with the time of the packet it just decoded: late by the padding. Its
position then ran ahead of the voice by the padding, 28 to 82 ms with the
padding the encoder leaves (measured on an Android 16 emulator, 2026-12-16).
With none, the clip's samples are stamped with their own time.
"""

from __future__ import annotations

import argparse
import filecmp
import json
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

# Masters kept but not shipped: lines the app no longer says.
RETIRED = "_retired"
# The course's words and lines, per tutor (see above).
UNITS = "units"
# What "Termin üben" says (see above).
APPOINTMENTS = "appointments"
INDEX = "index.json"

ENCODER = "aac_at"
BITRATE = "64k"
FRAME = 1024  # samples in an AAC-LC frame
PRIMING = 2112  # Apple's AAC encoder's start-up samples


def kind_of(rel: Path) -> str | None:
    """A tutor's line ('voice', in a folder), one of the lip-sync demo's
    words ('envelope', at the top of audio_masters/), or only heard (None: no
    frames): a unit's word, and what "Termin üben" says."""
    if len(rel.parts) == 1:
        return "envelope"
    if rel.parts[0] == APPOINTMENTS or (
            rel.parts[0] == UNITS and rel.stem.startswith("w_")):
        return None
    return "voice"


def suffixes_of(rel: Path) -> tuple[str, ...]:
    """What a master is shipped as: its clip, and its frames if it has any."""
    return (".m4a",) if kind_of(rel) is None else (".m4a", ".frames")


def unit_tutors(masters: list[Path]) -> set[str]:
    """The tutors whose unit clips are among [masters]."""
    found = set()
    for m in masters:
        rel = m.resolve().relative_to(MASTERS.resolve())
        if rel.parts[0] == UNITS and len(rel.parts) > 2:
            found.add(rel.parts[1])
    return found


def write_index(tutor: str, into: Path) -> Path:
    """Writes [tutor]'s units index (under [into]) from every unit master of
    theirs in audio_masters/: each clip's length, and a line's word starts.
    The same bytes for the same masters."""
    root = MASTERS / UNITS / tutor
    clips = {}
    for master in sorted(m for m in root.rglob("*.wav") if not retired(m)):
        rel = master.relative_to(root)
        rate, samples = master_shape(master)
        # (Half a ms up, as Dart's round(): the app's tests check it so.)
        entry: dict = {"ms": int(samples * 1000 / rate + 0.5)}
        if kind_of(master.relative_to(MASTERS)) is not None:
            entry["face"] = True
        words = master.with_suffix(".words.json")
        if words.exists():
            entry["starts"] = json.loads(words.read_text())["starts"]
        clips[rel.with_suffix("").as_posix()] = entry
    out = into / UNITS / tutor / INDEX
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps({"tutor": tutor, "clips": clips}, ensure_ascii=False,
                              sort_keys=True, separators=(",", ":")) + "\n")
    return out


def of_appointments(master: Path) -> bool:
    return master.resolve().relative_to(MASTERS.resolve()).parts[0] == APPOINTMENTS


def write_appointments_index(into: Path) -> Path:
    """Writes how long each sentence of "Termin üben" is (under [into]), from every
    master of them; an empty index while there are none."""
    clips = {}
    for master in sorted((MASTERS / APPOINTMENTS).glob("*.wav")):
        rate, samples = master_shape(master)
        clips[master.stem] = {"ms": int(samples * 1000 / rate + 0.5)}
    out = into / APPOINTMENTS / INDEX
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps({"clips": clips}, sort_keys=True,
                              separators=(",", ":")) + "\n")
    return out


def master_shape(path: Path) -> tuple[int, int]:
    """The sample rate and length in samples of a mono 16-bit WAV master."""
    with wave.open(str(path)) as w:
        if w.getnchannels() != 1 or w.getsampwidth() != 2:
            raise SystemExit(f"{path}: a master is a mono 16-bit WAV")
        return w.getframerate(), w.getnframes()


# --- the MP4 boxes ------------------------------------------------------------

_CONTAINERS = {b"moov", b"trak", b"mdia", b"minf", b"stbl", b"edts"}


class Box:
    """An MP4 box: a container's children, or a leaf's bytes after its header."""

    def __init__(self, kind: bytes, payload: bytes = b"", children: list[Box] | None = None):
        self.kind, self.payload, self.children = kind, payload, children

    def child(self, *path: bytes) -> Box:
        box = self
        for kind in path:
            found = [c for c in box.children or [] if c.kind == kind]
            if len(found) != 1:
                raise ValueError(f"expected one {kind.decode()} in {box.kind.decode()}")
            box = found[0]
        return box

    def to_bytes(self) -> bytes:
        body = (b"".join(c.to_bytes() for c in self.children)
                if self.children is not None else self.payload)
        if len(body) + 8 >= 1 << 32:
            raise ValueError("box too big")
        return struct.pack(">I4s", len(body) + 8, self.kind) + body


def parse(data: bytes, start: int = 0, end: int | None = None) -> list[Box]:
    end = len(data) if end is None else end
    boxes, at = [], start
    while at + 8 <= end:
        size, kind = struct.unpack(">I4s", data[at:at + 8])
        head = 8
        if size == 1:
            size, head = struct.unpack(">Q", data[at + 8:at + 16])[0], 16
        elif size == 0:
            size = end - at
        if size < head or at + size > end:
            raise ValueError("broken MP4 box")
        if kind in _CONTAINERS:
            boxes.append(Box(kind, children=parse(data, at + head, at + size)))
        else:
            boxes.append(Box(kind, payload=data[at + head:at + size]))
        at += size
    return boxes


class Root(Box):
    def __init__(self, data: bytes):
        super().__init__(b"root", children=parse(data))

    def to_bytes(self) -> bytes:
        return b"".join(c.to_bytes() for c in self.children)


def _full(box: Box) -> tuple[int, bytes]:
    """A full box's version and its fields after version and flags."""
    return box.payload[0], box.payload[4:]


def _set_duration(box: Box, at0: int, at1: int, value: int) -> None:
    """Sets a version 0/1 box's 32/64-bit field at body offset [at0]/[at1]."""
    data = bytearray(box.payload)
    if data[0] == 0:
        struct.pack_into(">I", data, at0, value)
    else:
        struct.pack_into(">Q", data, at1, value)
    box.payload = bytes(data)


def _runs(box: Box, width: int) -> list[tuple[int, ...]]:
    (count,) = struct.unpack_from(">I", box.payload, 4)
    fmt = ">" + "I" * width
    return [struct.unpack_from(fmt, box.payload, 8 + 4 * width * i) for i in range(count)]


def _put_runs(box: Box, runs: list[tuple[int, ...]], width: int) -> None:
    fmt = ">" + "I" * width
    box.payload = box.payload[:4] + struct.pack(">I", len(runs)) + b"".join(
        struct.pack(fmt, *r) for r in runs)


def timing(data: bytes) -> dict:
    """What an m4a says about its time: the movie's and the media's
    timescale and length, the edit list, and the sample durations."""
    moov = Root(data).child(b"moov")
    trak = moov.child(b"trak")
    stbl = trak.child(b"mdia", b"minf", b"stbl")

    def scale_length(box: Box) -> tuple[int, int]:
        v, f = _full(box)
        return struct.unpack_from(">II" if v == 0 else ">IQ", f, 8 if v == 0 else 16)

    movie_scale, movie_length = scale_length(moov.child(b"mvhd"))
    v, f = _full(trak.child(b"tkhd"))
    (track_length,) = struct.unpack_from(">I" if v == 0 else ">Q", f, 16 if v == 0 else 24)
    media_scale, media_length = scale_length(trak.child(b"mdia", b"mdhd"))
    elst = trak.child(b"edts", b"elst")
    v, f = _full(elst)
    (count,) = struct.unpack_from(">I", f, 0)
    edits = [struct.unpack_from(">Ii" if v == 0 else ">Qq", f, 4 + (12 if v == 0 else 20) * i)
             for i in range(count)]
    return dict(movie_scale=movie_scale, movie_length=movie_length,
                track_length=track_length, media_scale=media_scale,
                media_length=media_length, edits=edits,
                durations=_runs(stbl.child(b"stts"), 2))


def finish(path: Path, samples: int, rate: int, lead: int) -> None:
    """Makes the encoder's m4a play the master and nothing else: drops the
    packets past the master's end, and sets the edit list to skip [lead]
    samples (the priming and the silence before the master) and play
    [samples]; the movie's and the track's length are [samples] too (all in
    the master's timescale, which the media's and the movie's are)."""
    data = path.read_bytes()
    root = Root(data)
    moov = root.child(b"moov")
    trak = moov.child(b"trak")
    mdhd = trak.child(b"mdia", b"mdhd")
    stbl = trak.child(b"mdia", b"minf", b"stbl")
    t = timing(data)
    if t["movie_scale"] != rate or t["media_scale"] != rate:
        raise ValueError(f"{path}: timescale {t['movie_scale']}/{t['media_scale']}, not {rate}")
    if len(t["edits"]) != 1 or t["edits"][0][1] != PRIMING:
        raise ValueError(f"{path}: edit list {t['edits']}, expected one starting at {PRIMING}")
    if any(d != FRAME for _, d in t["durations"]):
        raise ValueError(f"{path}: packets of {t['durations']}, expected {FRAME} each")
    have = sum(n for n, _ in t["durations"])
    if (lead + samples) % FRAME:
        raise ValueError(f"{path}: {lead} + {samples} isn't whole AAC frames")
    keep = (lead + samples) // FRAME
    drop = have - keep
    if not 0 <= drop <= 2:
        raise ValueError(f"{path}: {have} packets, {keep} wanted")

    # The sample tables, less the last [drop] samples.
    stsz = stbl.child(b"stsz")
    size, count = struct.unpack_from(">II", stsz.payload, 4)
    sizes = ([size] * count if size else
             list(struct.unpack_from(f">{count}I", stsz.payload, 12)))
    stco = stbl.child(b"stco")
    offsets = [o for (o,) in _runs(stco, 1)]
    stsc = _runs(stbl.child(b"stsc"), 3)
    per_chunk = []
    for i, (first, n, _) in enumerate(stsc):
        last = stsc[i + 1][0] - 1 if i + 1 < len(stsc) else len(offsets)
        per_chunk += [n] * (last - first + 1)
    if sum(per_chunk) != count or count != have:
        raise ValueError(f"{path}: sample tables disagree")
    if any(sdi != 1 for _, _, sdi in stsc):
        raise ValueError(f"{path}: more than one sample description")
    dropped = sum(sizes[keep:])
    # Where the kept samples end in the file, if the dropped ones are all in
    # the last chunk (they are: one packet).
    end_of_kept = (offsets[-1] + sum(sizes[count - per_chunk[-1]:keep])
                   if drop <= per_chunk[-1] else None)
    for _ in range(drop):
        per_chunk[-1] -= 1
        if per_chunk[-1] == 0:
            per_chunk.pop()
            offsets.pop()
    sizes = sizes[:keep]
    runs: list[tuple[int, int, int]] = []
    for chunk, n in enumerate(per_chunk, 1):
        if not runs or runs[-1][1] != n:
            runs.append((chunk, n, 1))  # one sample description
    _put_runs(stbl.child(b"stsc"), runs, 3)
    _put_runs(stco, [(o,) for o in offsets], 1)
    stsz.payload = (stsz.payload[:4] + struct.pack(">II", size, keep)
                    + (b"" if size else struct.pack(f">{keep}I", *sizes)))
    _put_runs(stbl.child(b"stts"), [(keep, FRAME)], 2)
    for kind in (b"sbgp",):
        found = [c for c in stbl.children if c.kind == kind]
        for sbgp in found:
            v = sbgp.payload[0]
            head = 8 + (4 if v == 1 else 0)
            (n,) = struct.unpack_from(">I", sbgp.payload, head)
            entries = [list(struct.unpack_from(">II", sbgp.payload, head + 4 + 8 * i)) for i in range(n)]
            left = keep
            kept = []
            for c, g in entries:
                take = min(c, left)
                if take:
                    kept.append((take, g))
                left -= take
            sbgp.payload = (sbgp.payload[:head] + struct.pack(">I", len(kept))
                            + b"".join(struct.pack(">II", c, g) for c, g in kept))

    # The dropped packets' bytes, when they end the media data, go too. The
    # chunk offsets stay right: the media data comes before the movie box.
    at, mdat_end, order = 0, None, []
    for box in root.children:
        size = 8 + len(box.payload if box.children is None else box.to_bytes()[8:])
        order.append(box.kind)
        if box.kind == b"mdat":
            mdat_end = at + size
        at += size
    if order.count(b"mdat") != 1 or order.index(b"mdat") > order.index(b"moov"):
        raise ValueError(f"{path}: expected the media data before the movie box")
    if end_of_kept is not None and end_of_kept + dropped == mdat_end:
        mdat = root.child(b"mdat")
        mdat.payload = mdat.payload[: len(mdat.payload) - dropped]

    _set_duration(mdhd, 16, 24, keep * FRAME)
    _set_duration(moov.child(b"mvhd"), 16, 24, samples)
    _set_duration(trak.child(b"tkhd"), 20, 28, samples)
    elst = trak.child(b"edts", b"elst")
    elst.payload = struct.pack(">BBBBI", 0, 0, 0, 0, 1) + struct.pack(">IiHH", samples, lead, 1, 0)
    path.write_bytes(root.to_bytes())


# --- building ----------------------------------------------------------------

def encode(master: Path, out: Path) -> None:
    rate, samples = master_shape(master)
    # Silence before the master so that priming + silence + master is whole
    # frames; the input to the encoder is whole frames too (it needs that).
    silence = -(PRIMING + samples) % FRAME
    lead = PRIMING + silence
    whole = -(-(silence + samples) // FRAME) * FRAME
    out.parent.mkdir(parents=True, exist_ok=True)
    part = out.with_name(out.stem + ".part.m4a")
    subprocess.run(
        ["ffmpeg", "-v", "error", "-nostdin", "-y", "-i", str(master),
         "-af", f"adelay=delays={silence}S:all=1,apad=whole_len={whole}",
         "-c:a", ENCODER, "-b:a", BITRATE,
         "-aac_at_mode", "cbr", "-ac", "1", "-ar", str(rate),
         "-movie_timescale", str(rate), "-map_metadata", "-1",
         "-fflags", "+bitexact", "-flags:a", "+bitexact", str(part)],
        check=True,
    )
    finish(part, samples, rate, lead)
    part.replace(out)


def frames(jobs: list[tuple[str | None, Path, Path]]) -> None:
    """Writes each job's frames file (kind, master, out) with the app's Dart;
    a job of no kind (a unit's word) has none."""
    jobs = [j for j in jobs if j[0] is not None]
    if not jobs:
        return
    lines = "".join(f"{k}\t{m}\t{o}\n" for k, m, o in jobs)
    subprocess.run(["dart", "run", "tools/audio/clip_frames.dart"], input=lines.encode(),
                   cwd=APP, check=True, stdout=subprocess.DEVNULL)


def retired(master: Path) -> bool:
    """Whether a master is in audio_masters/_retired/: kept, never built."""
    return RETIRED in master.resolve().relative_to(MASTERS.resolve()).parts


def masters_in(paths: list[str]) -> list[Path]:
    if not paths:
        return sorted(m for m in MASTERS.rglob("*.wav") if not retired(m))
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
    return [m for m in found if not retired(m)]


def build(masters: list[Path], into: Path, *, everything: bool = False) -> None:
    def one(master: Path) -> tuple[str, Path, Path]:
        rel = master.resolve().relative_to(MASTERS.resolve())
        encode(master, into / rel.with_suffix(".m4a"))
        return kind_of(rel), master, into / rel.with_suffix(".frames")

    with ThreadPoolExecutor(max_workers=4) as pool:
        jobs = list(pool.map(one, masters))
    frames(jobs)
    for tutor in sorted(unit_tutors(masters)):
        write_index(tutor, into)
    if everything or any(map(of_appointments, masters)):
        write_appointments_index(into)


def outputs(root: Path) -> set[Path]:
    return {p.relative_to(root) for p in root.rglob("*")
            if p.suffix in (".m4a", ".frames")
            or (p.name == INDEX and (p.parent.parent.name == UNITS
                                     or p.parent == root / APPOINTMENTS))}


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
    expected = {rel.with_suffix(s)
                for rel in (m.resolve().relative_to(MASTERS.resolve()) for m in masters)
                for s in suffixes_of(rel)}
    expected |= {Path(UNITS) / t / INDEX for t in unit_tutors(masters)}
    if everything or any(map(of_appointments, masters)):
        expected.add(Path(APPOINTMENTS) / INDEX)

    if args.check:
        with tempfile.TemporaryDirectory() as tmp:
            build(masters, Path(tmp), everything=everything)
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

    build(masters, CLIPS, everything=everything)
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

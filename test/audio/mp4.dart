// Just enough of an MP4 (an .m4a clip) to read what a player is told about
// time: where the clip starts in the AAC and how long it lasts.
import 'dart:typed_data';

/// What an m4a says about its one audio track.
class M4aTiming {
  M4aTiming._({
    required this.brand,
    required this.codec,
    required this.channels,
    required this.movieScale,
    required this.movieLength,
    required this.trackLength,
    required this.mediaScale,
    required this.mediaLength,
    required this.edits,
    required this.packets,
  });

  factory M4aTiming.read(Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    final boxes = <String, List<(int, int)>>{};
    void walk(int start, int end, String path) {
      var at = start;
      while (at + 8 <= end) {
        var size = data.getUint32(at);
        final kind = String.fromCharCodes(bytes.sublist(at + 4, at + 8));
        var head = 8;
        if (size == 1) {
          size = data.getUint64(at + 8);
          head = 16;
        } else if (size == 0) {
          size = end - at;
        }
        final here = path.isEmpty ? kind : '$path/$kind';
        (boxes[here] ??= []).add((at + head, at + size));
        if (const {
          'moov',
          'trak',
          'mdia',
          'minf',
          'stbl',
          'edts',
        }.contains(kind)) {
          walk(at + head, at + size, here);
        }
        at += size;
      }
    }

    walk(0, bytes.length, '');
    int one(String path) {
      final found = boxes[path] ?? const [];
      if (found.length != 1) {
        throw FormatException('expected one $path, found ${found.length}');
      }
      return found.single.$1;
    }

    const stbl = 'moov/trak/mdia/minf/stbl';
    final ftyp = one('ftyp');
    final mvhd = one('moov/mvhd');
    final tkhd = one('moov/trak/tkhd');
    final mdhd = one('moov/trak/mdia/mdhd');
    final elst = one('moov/trak/edts/elst');
    final stsd = one('$stbl/stsd');
    final stts = one('$stbl/stts');
    bool v1(int body) => data.getUint8(body) == 1;
    int u(int at, bool wide) => wide ? data.getUint64(at) : data.getUint32(at);
    int s(int at, bool wide) => wide ? data.getInt64(at) : data.getInt32(at);

    final edits = <(int, int)>[
      for (var i = 0; i < data.getUint32(elst + 4); i++)
        v1(elst)
            ? (u(elst + 8 + 20 * i, true), s(elst + 16 + 20 * i, true))
            : (u(elst + 8 + 12 * i, false), s(elst + 12 + 12 * i, false)),
    ];
    final packets = <(int, int)>[
      for (var i = 0; i < data.getUint32(stts + 4); i++)
        (data.getUint32(stts + 8 + 8 * i), data.getUint32(stts + 12 + 8 * i)),
    ];
    // The first sample entry: its format, then (an audio entry) the
    // channel count 16 bytes into its fields.
    final entry = stsd + 8;
    return M4aTiming._(
      brand: String.fromCharCodes(bytes.sublist(ftyp, ftyp + 4)),
      codec: String.fromCharCodes(bytes.sublist(entry + 4, entry + 8)),
      channels: data.getUint16(entry + 8 + 16),
      movieScale: data.getUint32(mvhd + (v1(mvhd) ? 20 : 12)),
      movieLength: u(mvhd + (v1(mvhd) ? 24 : 16), v1(mvhd)),
      trackLength: u(tkhd + (v1(tkhd) ? 28 : 20), v1(tkhd)),
      mediaScale: data.getUint32(mdhd + (v1(mdhd) ? 20 : 12)),
      mediaLength: u(mdhd + (v1(mdhd) ? 24 : 16), v1(mdhd)),
      edits: edits,
      packets: packets,
    );
  }

  final String brand, codec;
  final int channels;
  final int movieScale, movieLength, trackLength, mediaScale, mediaLength;

  /// The edit list: (how long, from where in the media), each in its own
  /// timescale (the movie's, the media's).
  final List<(int, int)> edits;

  /// The sample durations: (how many, each this long).
  final List<(int, int)> packets;
}

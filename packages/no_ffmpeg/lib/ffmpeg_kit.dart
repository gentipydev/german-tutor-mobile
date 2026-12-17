import 'ffmpeg_session.dart';

/// No FFmpeg here: every call fails at once, calmly. whisper_ggml then reads
/// the file it was given as it is.
abstract final class FFmpegKit {
  static Future<FFmpegSession> executeWithArguments(
    List<String> arguments,
  ) async => const FFmpegSession();
}

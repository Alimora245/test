import 'package:ffmpeg_kit_flutter_new_audio/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_audio/return_code.dart';

class MediaException implements Exception {
  MediaException(this.message);

  final String message;

  @override
  String toString() => 'MediaException: $message';
}

/// FFmpeg commands for taking the sound out of a video and putting new
/// sound in.
class MediaTools {
  /// Mono MP3 of the video's sound, ready to send to ElevenLabs.
  static String extractAudioCommand(String video, String audioOut) =>
      '-y -i "$video" -vn -ac 1 -ar 44100 -c:a libmp3lame -b:a 128k "$audioOut"';

  /// Copies the video's picture as it is and replaces its sound with
  /// [audio]. Stops at whichever is shorter.
  static String replaceAudioCommand(String video, String audio, String out) =>
      '-y -i "$video" -i "$audio" -map 0:v:0 -map 1:a:0 '
      '-c:v copy -c:a aac -b:a 192k -shortest "$out"';

  static Future<void> extractAudio(String video, String audioOut) =>
      _run(extractAudioCommand(video, audioOut),
          'ما قدرت أطلّع الصوت من الفيديو. هل الفيديو فيه صوت؟');

  static Future<void> replaceAudio(String video, String audio, String out) =>
      _run(replaceAudioCommand(video, audio, out),
          'ما قدرت أركّب الصوت الجديد على الفيديو.');

  static Future<void> _run(String command, String error) async {
    final session = await FFmpegKit.execute(command);
    final code = await session.getReturnCode();
    if (!ReturnCode.isSuccess(code)) {
      throw MediaException(error);
    }
  }
}

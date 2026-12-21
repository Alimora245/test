import 'package:ffmpeg_kit_flutter_new_audio/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_audio/return_code.dart';

/// Which FFmpeg step failed. The screen shows it in the user's language.
enum MediaError { extract, merge, effect }

class MediaException implements Exception {
  MediaException(this.error);

  final MediaError error;

  @override
  String toString() => 'MediaException: ${error.name}';
}

/// FFmpeg commands for taking the sound out of a video and putting new
/// sound in.
class MediaTools {
  /// Mono MP3 of the video's sound, ready to send to the voice service.
  /// With [denoise] it also cleans up background noise first.
  static String extractAudioCommand(String video, String audioOut,
          {bool denoise = false}) =>
      '-y -i "$video" -vn ${denoise ? '-af afftdn=nf=-25 ' : ''}'
      '-ac 1 -ar 44100 -c:a libmp3lame -b:a 128k "$audioOut"';

  /// Copies the video's picture as it is and replaces its sound with
  /// [audio]. Stops at whichever is shorter.
  static String replaceAudioCommand(String video, String audio, String out) =>
      '-y -i "$video" -i "$audio" -map 0:v:0 -map 1:a:0 '
      '-c:v copy -c:a aac -b:a 192k -shortest "$out"';

  static Future<void> extractAudio(String video, String audioOut,
          {bool denoise = false}) =>
      _run(extractAudioCommand(video, audioOut, denoise: denoise),
          MediaError.extract);

  static Future<void> replaceAudio(String video, String audio, String out) =>
      _run(replaceAudioCommand(video, audio, out), MediaError.merge);

  static Future<void> _run(String command, MediaError error) async {
    final session = await FFmpegKit.execute(command);
    final code = await session.getReturnCode();
    if (!ReturnCode.isSuccess(code)) {
      throw MediaException(error);
    }
  }
}

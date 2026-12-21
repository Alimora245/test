import 'package:ffmpeg_kit_flutter_new_audio/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_audio/return_code.dart';

import 'media_tools.dart';

/// Voice effects made on the phone with FFmpeg: no internet, no limit.
enum VoiceEffect {
  robot,
  chipmunk,
  monster,
  echo,
  radio,
  underwater,
  alien,
  stadium,
  reverse;

  static VoiceEffect? byName(String? name) {
    for (final e in values) {
      if (e.name == name) return e;
    }
    return null;
  }
}

/// Builds and runs the FFmpeg commands for [VoiceEffect]s.
class Effects {
  static const _rate = 44100;

  /// Background noise cleanup, put before the effect when asked for.
  static const denoiseFilter = 'afftdn=nf=-25';

  /// Raises (factor > 1) or lowers the pitch and keeps the speed.
  static String _pitch(double factor) {
    final tempo = (1 / factor).toStringAsFixed(6);
    return 'aresample=$_rate,asetrate=${(_rate * factor).round()},'
        'aresample=$_rate,atempo=$tempo';
  }

  /// FFmpeg audio filter for [effect].
  static String filter(VoiceEffect effect, {bool denoise = false}) {
    final f = switch (effect) {
      VoiceEffect.robot => "afftfilt=real='hypot(re,im)*sin(0)'"
          ":imag='hypot(re,im)*cos(0)':win_size=512:overlap=0.75",
      VoiceEffect.chipmunk => _pitch(1.5),
      VoiceEffect.monster => _pitch(0.7),
      VoiceEffect.echo => 'aecho=0.8:0.88:60|120:0.4|0.3',
      VoiceEffect.radio => 'highpass=f=300,lowpass=f=3000,volume=1.5',
      VoiceEffect.underwater => 'lowpass=f=500,volume=2',
      VoiceEffect.alien => '${_pitch(1.25)},vibrato=f=8:d=0.5',
      VoiceEffect.stadium => 'aecho=0.8:0.9:1000|1800:0.3|0.25',
      VoiceEffect.reverse => 'areverse',
    };
    return denoise ? '$denoiseFilter,$f' : f;
  }

  /// Arguments that copy the picture and put [effect] on the sound.
  static List<String> arguments(
    String video,
    String out,
    VoiceEffect effect, {
    bool denoise = false,
  }) =>
      [
        '-y', '-i', video, //
        '-af', filter(effect, denoise: denoise),
        '-map', '0:v:0?', '-map', '0:a:0',
        '-c:v', 'copy', '-c:a', 'aac', '-b:a', '192k',
        out,
      ];

  static Future<void> apply(
    String video,
    String out,
    VoiceEffect effect, {
    bool denoise = false,
  }) async {
    final session = await FFmpegKit.executeWithArguments(
        arguments(video, out, effect, denoise: denoise));
    if (!ReturnCode.isSuccess(await session.getReturnCode())) {
      throw MediaException(MediaError.effect);
    }
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:voice_changer/media_tools.dart';

void main() {
  test('extract command drops the picture and writes mono mp3', () {
    final cmd = MediaTools.extractAudioCommand('/v/in.mp4', '/t/a.mp3');
    expect(cmd, contains('-i "/v/in.mp4"'));
    expect(cmd, contains('-vn'));
    expect(cmd, contains('-ac 1'));
    expect(cmd, contains('libmp3lame'));
    expect(cmd, endsWith('"/t/a.mp3"'));
  });

  test('replace command keeps the picture and uses the new sound', () {
    final cmd = MediaTools.replaceAudioCommand('/v/in.mp4', '/t/new.mp3', '/t/out.mp4');
    expect(cmd, contains('-map 0:v:0 -map 1:a:0'));
    expect(cmd, contains('-c:v copy'));
    expect(cmd, contains('-shortest'));
    expect(cmd, endsWith('"/t/out.mp4"'));
  });
}

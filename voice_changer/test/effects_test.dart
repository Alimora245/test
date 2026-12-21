import 'package:flutter_test/flutter_test.dart';
import 'package:voice_changer/effects.dart';
import 'package:voice_changer/history.dart';
import 'package:voice_changer/media_tools.dart';

void main() {
  test('every effect has a filter', () {
    for (final e in VoiceEffect.values) {
      expect(Effects.filter(e), isNotEmpty, reason: e.name);
      expect(Effects.filter(e, denoise: true), startsWith('${Effects.denoiseFilter},'));
    }
  });

  test('pitch effects keep the speed', () {
    expect(Effects.filter(VoiceEffect.chipmunk),
        'aresample=44100,asetrate=66150,aresample=44100,atempo=0.666667');
    expect(Effects.filter(VoiceEffect.monster), contains('asetrate=30870'));
  });

  test('effect arguments copy the picture and re-encode the sound', () {
    final args = Effects.arguments('/v/in.mp4', '/t/out.mp4', VoiceEffect.echo);
    expect(args.first, '-y');
    expect(args, containsAllInOrder(['-i', '/v/in.mp4', '-af']));
    expect(args, containsAllInOrder(['-c:v', 'copy', '-c:a', 'aac']));
    expect(args.last, '/t/out.mp4');
  });

  test('VoiceEffect.byName', () {
    expect(VoiceEffect.byName('robot'), VoiceEffect.robot);
    expect(VoiceEffect.byName('nope'), isNull);
    expect(VoiceEffect.byName(null), isNull);
  });

  test('extract can clean up noise first', () {
    expect(MediaTools.extractAudioCommand('a', 'b'), isNot(contains('afftdn')));
    expect(MediaTools.extractAudioCommand('a', 'b', denoise: true), contains('-af afftdn'));
  });

  test('history survives a round trip and ignores junk', () {
    final items = [
      HistoryItem(path: '/h/1.mp4', created: DateTime.utc(2026, 12, 1, 9), label: 'robot'),
      HistoryItem(path: '/h/2.mp4', created: DateTime.utc(2026, 12, 2), label: 'ai'),
    ];
    final back = HistoryItem.decode(HistoryItem.encode(items));
    expect([for (final i in back) i.path], ['/h/1.mp4', '/h/2.mp4']);
    expect(back.first.created, items.first.created);
    expect(back.last.label, 'ai');

    expect(HistoryItem.decode('not json'), isEmpty);
    expect(HistoryItem.decode('{"a":1}'), isEmpty);
    expect(HistoryItem.decode('[{"path":1}, {"path":"/x","created":"2026-01-01","label":"echo"}]'),
        hasLength(1));
  });
}

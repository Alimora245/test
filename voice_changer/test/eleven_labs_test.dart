import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:voice_changer/eleven_labs.dart';

void main() {
  test('lists voices with cloned ones first', () async {
    late http.Request sent;
    final client = ElevenLabsClient(
      apiKey: 'key123',
      client: MockClient((request) async {
        sent = request;
        return http.Response(
          jsonEncode({
            'voices': [
              {'voice_id': 'a', 'name': 'Rachel', 'category': 'premade'},
              {'voice_id': 'b', 'name': 'خالي', 'category': 'cloned'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );

    final voices = await client.listVoices();
    expect(sent.url.toString(), 'https://api.elevenlabs.io/v1/voices');
    expect(sent.headers['xi-api-key'], 'key123');
    expect(voices.map((v) => v.id), ['b', 'a']);
    expect(voices.first.name, 'خالي');
    expect(voices.first.isCloned, isTrue);
  });

  test('speech to speech sends the audio to the chosen voice', () async {
    late http.Request sent;
    final client = ElevenLabsClient(
      apiKey: 'k',
      client: MockClient((request) async {
        sent = request;
        return http.Response.bytes([1, 2, 3], 200);
      }),
    );

    final result = await client.speechToSpeech(
      voiceId: 'voice42',
      audio: Uint8List.fromList([9, 9, 9]),
    );
    expect(result, [1, 2, 3]);
    expect(sent.method, 'POST');
    expect(sent.url.path, '/v1/speech-to-speech/voice42');
    expect(sent.url.queryParameters['output_format'], 'mp3_44100_128');
    final body = latin1.decode(sent.bodyBytes);
    expect(body, contains('name="model_id"'));
    expect(body, contains(ElevenLabsClient.speechToSpeechModel));
    expect(body, contains('name="audio"'));
  });

  test('adding a voice uploads every sample', () async {
    late http.Request sent;
    final client = ElevenLabsClient(
      apiKey: 'k',
      client: MockClient((request) async {
        sent = request;
        return http.Response(jsonEncode({'voice_id': 'new1'}), 200);
      }),
    );

    final id = await client.addVoice(
      name: 'uncle',
      samples: [
        (filename: 'one.mp3', bytes: Uint8List.fromList([1])),
        (filename: 'two.mp3', bytes: Uint8List.fromList([2])),
      ],
    );
    expect(id, 'new1');
    expect(sent.url.path, '/v1/voices/add');
    final body = latin1.decode(sent.bodyBytes);
    expect('name="files"'.allMatches(body).length, 2);
    expect(body, contains('uncle'));
  });

  test('errors become a readable exception', () async {
    final client = ElevenLabsClient(
      apiKey: 'bad',
      client: MockClient((_) async => http.Response('{"detail":"invalid"}', 401)),
    );
    expect(
      client.listVoices,
      throwsA(isA<ElevenLabsException>()
          .having((e) => e.statusCode, 'statusCode', 401)
          .having((e) => e.message, 'message', contains('مفتاح'))),
    );
  });
}

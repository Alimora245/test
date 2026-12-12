import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:voice_changer/free_voice.dart';

const _base = FreeVoiceClient.defaultSpaceUrl;

Map<String, dynamic> _param(String name, String label, String component,
        {Object? defaultValue, bool hasDefault = false}) =>
    {
      'parameter_name': name,
      'label': label,
      'component': component,
      'parameter_has_default': hasDefault,
      'parameter_default': defaultValue,
    };

final _info = {
  'named_endpoints': {
    '/voice_conversion_f0': {
      'parameters': [
        _param('source', 'Source Audio', 'Audio'),
        _param('target', 'Reference Audio', 'Audio'),
        _param('pitch', 'Pitch shift', 'Slider', defaultValue: 0, hasDefault: true),
      ],
    },
    '/voice_conversion': {
      'parameters': [
        _param('source', 'Source Audio / 源音频', 'Audio'),
        _param('target', 'Reference Audio / 参考音频', 'Audio'),
        _param('steps', 'Diffusion Steps', 'Slider', defaultValue: 10, hasDefault: true),
        _param('cfg', 'CFG rate', 'Slider', defaultValue: 0.7, hasDefault: true),
      ],
    },
    '/unrelated': {
      'parameters': [_param('text', 'Text', 'Textbox')],
    },
  },
};

void main() {
  test('picks plain voice conversion and finds the reference input', () {
    final e = FreeVoiceClient.pickEndpoint(_info)!;
    expect(e.name, 'voice_conversion');
    expect(e.sourceIndex, 0);
    expect(e.referenceIndex, 1);
    expect(FreeVoiceClient.buildData(e, 'SRC', 'REF'), ['SRC', 'REF', 10, 0.7]);
  });

  test('works when the reference comes first', () {
    final info = {
      'named_endpoints': {
        '/predict': {
          'parameters': [
            _param('ref', 'Target voice', 'Audio'),
            _param('src', 'Input speech', 'Audio'),
          ],
        },
      },
    };
    final e = FreeVoiceClient.pickEndpoint(info)!;
    expect(e.referenceIndex, 0);
    expect(e.sourceIndex, 1);
  });

  test('no endpoint with two audio inputs gives null', () {
    expect(
      FreeVoiceClient.pickEndpoint({
        'named_endpoints': {
          '/tts': {'parameters': [_param('t', 'Text', 'Textbox'), _param('a', 'A', 'Audio')]},
        },
      }),
      isNull,
    );
  });

  test('reads the final file from streamed events', () {
    final outputs = FreeVoiceClient.parseEvents(
      'event: generating\ndata: [null, null]\n\n'
      'event: heartbeat\ndata: null\n\n'
      'event: complete\n'
      'data: [{"path": "/t/chunk.mp3", "url": "$_base/gradio_api/file=/t/chunk.mp3"}, '
      '{"path": "/t/full.wav", "url": "$_base/gradio_api/file=/t/full.wav"}]\n\n',
    );
    expect(FreeVoiceClient.lastFileUrl(outputs), '$_base/gradio_api/file=/t/full.wav');
  });

  test('a quota error explains the daily limit', () {
    expect(
      () => FreeVoiceClient.parseEvents(
        'event: error\ndata: "You have exceeded your GPU quota"\n\n',
      ),
      throwsA(isA<FreeVoiceException>()
          .having((e) => e.error, 'error', FreeVoiceError.quota)),
    );
  });

  test('full conversion: discover, upload, call, download', () async {
    final uploads = <String>[];
    Map<String, dynamic>? callBody;
    String? auth;

    final client = FreeVoiceClient(
      token: 'hf_x',
      client: MockClient((request) async {
        auth = request.headers['Authorization'];
        final path = request.url.path;
        if (request.method == 'GET' && path == '/gradio_api/info') {
          return http.Response.bytes(utf8.encode(jsonEncode(_info)), 200);
        }
        if (request.method == 'POST' && path == '/gradio_api/upload') {
          final body = latin1.decode(request.bodyBytes);
          final name = RegExp(r'filename="([^"]+)"').firstMatch(body)!.group(1)!;
          uploads.add(name);
          return http.Response(jsonEncode(['/tmp/gradio/$name']), 200);
        }
        if (request.method == 'POST' && path == '/gradio_api/call/voice_conversion') {
          callBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(jsonEncode({'event_id': 'e1'}), 200);
        }
        if (request.method == 'GET' && path == '/gradio_api/call/voice_conversion/e1') {
          return http.Response(
            'event: complete\n'
            'data: [null, {"path": "/tmp/out.wav", "url": "$_base/gradio_api/file=/tmp/out.wav"}]\n\n',
            200,
          );
        }
        if (request.method == 'GET' && path == '/gradio_api/file=/tmp/out.wav') {
          return http.Response.bytes([7, 7, 7], 200);
        }
        return http.Response('not found: ${request.method} $path', 404);
      }),
    );

    final result = await client.convert(
      source: Uint8List.fromList([1]),
      sourceName: 'speech.mp3',
      reference: Uint8List.fromList([2]),
      referenceName: 'uncle.m4a',
    );

    expect(result.bytes, [7, 7, 7]);
    expect(result.extension, 'wav');
    expect(uploads, ['speech.mp3', 'uncle.m4a']);
    expect(auth, 'Bearer hf_x');
    final data = callBody!['data'] as List<dynamic>;
    expect((data[0] as Map)['path'], '/tmp/gradio/speech.mp3');
    expect((data[1] as Map)['path'], '/tmp/gradio/uncle.m4a');
    expect(data.sublist(2), [10, 0.7]);
  });

  test('falls back to the older API paths', () async {
    final client = FreeVoiceClient(
      client: MockClient((request) async {
        if (request.url.path == '/info') return http.Response.bytes(utf8.encode(jsonEncode(_info)), 200);
        return http.Response('', 404);
      }),
    );
    final e = await client.discover();
    expect(e.name, 'voice_conversion');
  });

  test('a sleeping service gives a friendly message', () async {
    final client = FreeVoiceClient(
      client: MockClient((_) async => http.Response('', 503)),
    );
    expect(
      client.discover,
      throwsA(isA<FreeVoiceException>().having((e) => e.error, 'error', FreeVoiceError.asleep)),
    );
  });
}

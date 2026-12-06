import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// A voice in the user's ElevenLabs account.
class Voice {
  const Voice({required this.id, required this.name, required this.category});

  factory Voice.fromJson(Map<String, dynamic> json) => Voice(
        id: json['voice_id'] as String,
        name: json['name'] as String? ?? '',
        category: json['category'] as String? ?? '',
      );

  final String id;
  final String name;

  /// "cloned" for voices the user made, "premade" for ElevenLabs' own.
  final String category;

  bool get isCloned => category == 'cloned' || category == 'professional';
}

class ElevenLabsException implements Exception {
  ElevenLabsException(this.statusCode, this.body);

  final int statusCode;
  final String body;

  /// A short explanation in Arabic for the user.
  String get message => switch (statusCode) {
        401 => 'مفتاح API غير صحيح. تأكد منه في الإعدادات.',
        402 || 403 =>
          'حسابك في ElevenLabs ما يسمح بهذا. تحتاج خطة فيها استنساخ الصوت.',
        422 => 'الملف غير مدعوم أو طويل جداً.',
        429 => 'طلبات كثيرة أو خلص رصيدك في ElevenLabs. حاول بعد شوي.',
        _ => 'صار خطأ من ElevenLabs (رمز $statusCode).',
      };

  @override
  String toString() => 'ElevenLabsException($statusCode): $body';
}

/// The parts of the ElevenLabs API this app uses.
class ElevenLabsClient {
  ElevenLabsClient({required this.apiKey, http.Client? client})
      : _client = client ?? http.Client();

  static final Uri _base = Uri.parse('https://api.elevenlabs.io');

  /// Model that turns one voice into another, multilingual (Arabic included).
  static const String speechToSpeechModel = 'eleven_multilingual_sts_v2';

  final String apiKey;
  final http.Client _client;

  Map<String, String> get _headers => {'xi-api-key': apiKey};

  /// All voices in the account, cloned ones first.
  Future<List<Voice>> listVoices() async {
    final response = await _client.get(
      _base.replace(path: '/v1/voices'),
      headers: _headers,
    );
    _check(response.statusCode, response.body);
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final voices = [
      for (final v in json['voices'] as List<dynamic>)
        Voice.fromJson(v as Map<String, dynamic>),
    ];
    voices.sort((a, b) {
      if (a.isCloned != b.isCloned) return a.isCloned ? -1 : 1;
      return a.name.compareTo(b.name);
    });
    return voices;
  }

  /// Makes a new cloned voice from recordings of the person's voice.
  /// Returns the new voice's id.
  Future<String> addVoice({
    required String name,
    required List<({String filename, Uint8List bytes})> samples,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      _base.replace(path: '/v1/voices/add'),
    )
      ..headers.addAll(_headers)
      ..fields['name'] = name
      ..fields['remove_background_noise'] = 'true';
    for (final s in samples) {
      request.files.add(
        http.MultipartFile.fromBytes('files', s.bytes, filename: s.filename),
      );
    }
    final response = await http.Response.fromStream(await _client.send(request));
    _check(response.statusCode, response.body);
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    return json['voice_id'] as String;
  }

  /// Says what is said in [audio] again, in the voice [voiceId], keeping the
  /// speaker's timing and tone. Returns MP3 bytes.
  Future<Uint8List> speechToSpeech({
    required String voiceId,
    required Uint8List audio,
    String filename = 'speech.mp3',
    bool removeBackgroundNoise = true,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      _base.replace(
        path: '/v1/speech-to-speech/$voiceId',
        queryParameters: {'output_format': 'mp3_44100_128'},
      ),
    )
      ..headers.addAll(_headers)
      ..fields['model_id'] = speechToSpeechModel
      ..fields['remove_background_noise'] = removeBackgroundNoise.toString()
      ..files.add(http.MultipartFile.fromBytes('audio', audio, filename: filename));
    final response = await http.Response.fromStream(await _client.send(request));
    _check(response.statusCode, response.body);
    return response.bodyBytes;
  }

  void _check(int status, String body) {
    if (status < 200 || status >= 300) throw ElevenLabsException(status, body);
  }

  void close() => _client.close();
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Error from the free voice service, with a message in Arabic.
class FreeVoiceException implements Exception {
  FreeVoiceException(this.message, [this.details]);

  final String message;
  final String? details;

  @override
  String toString() => 'FreeVoiceException: $message ${details ?? ''}';
}

/// Converted audio and its file extension (e.g. "wav").
typedef ConvertedAudio = ({Uint8List bytes, String extension});

/// The endpoint chosen on the service, and where its two audio inputs go.
class VoiceEndpoint {
  const VoiceEndpoint({
    required this.name,
    required this.parameters,
    required this.sourceIndex,
    required this.referenceIndex,
  });

  /// Endpoint name without the leading slash, e.g. "voice_conversion".
  final String name;
  final List<Map<String, dynamic>> parameters;
  final int sourceIndex;
  final int referenceIndex;
}

/// Calls a free voice conversion demo (by default Seed-VC) hosted on
/// Hugging Face Spaces, through Gradio's HTTP API.
///
/// The service's API is read from the service itself the first time
/// ([discover]): it looks for the endpoint that takes two audio files (your
/// speech and a sample of the target voice), and fills every other setting
/// with the service's own default. That keeps working if the demo changes
/// its sliders, as long as it still takes those two audio files.
class FreeVoiceClient {
  FreeVoiceClient({
    String? spaceUrl,
    this.token,
    http.Client? client,
  })  : baseUrl = _normalise(spaceUrl ?? defaultSpaceUrl),
        _client = client ?? http.Client();

  /// Seed-VC: zero-shot voice conversion, needs only a short sample of the
  /// target voice. https://huggingface.co/spaces/Plachta/Seed-VC
  static const String defaultSpaceUrl = 'https://plachta-seed-vc.hf.space';

  final String baseUrl;

  /// Optional free Hugging Face access token, for a bigger daily GPU quota.
  final String? token;
  final http.Client _client;

  /// "/gradio_api" on Gradio 5 and later, "" on Gradio 4.
  String? _prefix;
  VoiceEndpoint? _endpoint;

  static String _normalise(String url) {
    var u = url.trim();
    if (u.endsWith('/')) u = u.substring(0, u.length - 1);
    return u;
  }

  Map<String, String> get _authHeaders => {
        if (token != null && token!.trim().isNotEmpty)
          'Authorization': 'Bearer ${token!.trim()}',
      };

  Uri _uri(String path) => Uri.parse('$baseUrl${_prefix ?? ''}$path');

  /// Reads the service's API and picks the voice conversion endpoint.
  Future<VoiceEndpoint> discover() async {
    final cached = _endpoint;
    if (cached != null) return cached;

    Map<String, dynamic>? info;
    for (final prefix in ['/gradio_api', '']) {
      final response = await _client.get(
        Uri.parse('$baseUrl$prefix/info'),
        headers: _authHeaders,
      );
      if (response.statusCode == 200) {
        _prefix = prefix;
        info = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        break;
      }
      if (response.statusCode == 503 || response.statusCode == 502) {
        throw FreeVoiceException(
          'الخدمة المجانية نايمة أو تشتغل الحين. جرّب بعد دقيقة أو دقيقتين.',
        );
      }
    }
    if (info == null) {
      throw FreeVoiceException('ما قدرت أوصل للخدمة المجانية. تأكد من الرابط والإنترنت.');
    }

    final endpoint = pickEndpoint(info);
    if (endpoint == null) {
      throw FreeVoiceException(
        'الخدمة ما فيها تحويل صوت بملفين (صوتك وصوت المرجع). جرّب رابط ثاني.',
      );
    }
    return _endpoint = endpoint;
  }

  /// Picks the endpoint with two audio inputs, preferring plain voice
  /// conversion over singing / pitch versions.
  static VoiceEndpoint? pickEndpoint(Map<String, dynamic> info) {
    final named = (info['named_endpoints'] as Map<String, dynamic>?) ?? const {};
    VoiceEndpoint? best;
    var bestScore = -1;

    for (final entry in named.entries) {
      final params = [
        for (final p in ((entry.value as Map<String, dynamic>)['parameters'] as List<dynamic>? ??
            const []))
          p as Map<String, dynamic>,
      ];
      final audio = <int>[
        for (var i = 0; i < params.length; i++)
          if (_isAudio(params[i])) i,
      ];
      if (audio.length < 2) continue;

      var reference = audio.firstWhere(
        (i) => _isReference(params[i]),
        orElse: () => audio[1],
      );
      final source = audio.firstWhere((i) => i != reference);
      if (source == reference) reference = audio[1];

      final name = entry.key.startsWith('/') ? entry.key.substring(1) : entry.key;
      final lower = name.toLowerCase();
      var score = 1;
      if (lower.contains('voice') || lower.contains('conver')) score += 2;
      if (lower.contains('sing') || lower.contains('f0')) score -= 2;
      if (score > bestScore) {
        bestScore = score;
        best = VoiceEndpoint(
          name: name,
          parameters: params,
          sourceIndex: source,
          referenceIndex: reference,
        );
      }
    }
    return best;
  }

  static bool _isAudio(Map<String, dynamic> p) =>
      (p['component'] as String? ?? '').toLowerCase() == 'audio';

  static bool _isReference(Map<String, dynamic> p) {
    final text = '${p['label'] ?? ''} ${p['parameter_name'] ?? ''}'.toLowerCase();
    return text.contains('ref') ||
        text.contains('target') ||
        text.contains('参考') ||
        text.contains('مرجع');
  }

  /// Uploads a file to the service and returns its path on the server.
  Future<String> _upload(Uint8List bytes, String filename) async {
    final request = http.MultipartRequest('POST', _uri('/upload'))
      ..headers.addAll(_authHeaders)
      ..files.add(http.MultipartFile.fromBytes('files', bytes, filename: filename));
    final response = await http.Response.fromStream(await _client.send(request));
    if (response.statusCode != 200) {
      throw FreeVoiceException('ما قدرت أرفع الملف للخدمة.', response.body);
    }
    final paths = jsonDecode(response.body) as List<dynamic>;
    return paths.first as String;
  }

  static Map<String, dynamic> _fileData(String path) => {
        'path': path,
        'meta': {'_type': 'gradio.FileData'},
      };

  /// Says the speech in [source] again in the voice of [reference].
  Future<ConvertedAudio> convert({
    required Uint8List source,
    required String sourceName,
    required Uint8List reference,
    required String referenceName,
  }) async {
    final endpoint = await discover();
    final sourcePath = await _upload(source, sourceName);
    final referencePath = await _upload(reference, referenceName);

    final data = buildData(
      endpoint,
      _fileData(sourcePath),
      _fileData(referencePath),
    );

    final start = await _client.post(
      _uri('/call/${endpoint.name}'),
      headers: {..._authHeaders, 'Content-Type': 'application/json'},
      body: jsonEncode({'data': data}),
    );
    if (start.statusCode != 200) {
      throw FreeVoiceException('الخدمة رفضت الطلب.', start.body);
    }
    final eventId = (jsonDecode(start.body) as Map<String, dynamic>)['event_id'] as String;

    final result = await _client.get(
      _uri('/call/${endpoint.name}/$eventId'),
      headers: _authHeaders,
    );
    final outputs = parseEvents(utf8.decode(result.bodyBytes));
    final url = lastFileUrl(outputs);
    if (url == null) {
      throw FreeVoiceException('الخدمة ما رجّعت صوت.');
    }

    final download = await _client.get(Uri.parse(_absolute(url)), headers: _authHeaders);
    if (download.statusCode != 200) {
      throw FreeVoiceException('ما قدرت أنزّل الصوت المحوّل.', download.body);
    }
    return (bytes: download.bodyBytes, extension: _extension(url));
  }

  /// Arguments for the endpoint: the two audio files in their places, and
  /// the service's default for everything else.
  static List<Object?> buildData(
    VoiceEndpoint endpoint,
    Object source,
    Object reference,
  ) =>
      [
        for (var i = 0; i < endpoint.parameters.length; i++)
          if (i == endpoint.sourceIndex)
            source
          else if (i == endpoint.referenceIndex)
            reference
          else
            endpoint.parameters[i]['parameter_has_default'] == true
                ? endpoint.parameters[i]['parameter_default']
                : null,
      ];

  /// Reads Gradio's server-sent events and returns the final outputs.
  /// Throws if the service reports an error.
  static List<dynamic> parseEvents(String body) {
    String? event;
    List<dynamic>? last;
    for (final rawLine in const LineSplitter().convert(body)) {
      final line = rawLine.trim();
      if (line.startsWith('event:')) {
        event = line.substring(6).trim();
      } else if (line.startsWith('data:')) {
        final payload = line.substring(5).trim();
        if (event == 'error') {
          final quota = payload.toLowerCase().contains('quota');
          throw FreeVoiceException(
            quota
                ? 'خلص الحد المجاني اليومي للخدمة. جرّب بكرة، أو حط توكن Hugging Face مجاني في الإعدادات.'
                : 'الخدمة رجّعت خطأ. جرّب فيديو أقصر أو حاول بعد شوي.',
            payload,
          );
        }
        if ((event == 'complete' || event == 'generating') && payload.isNotEmpty) {
          final decoded = jsonDecode(payload);
          if (decoded is List) last = decoded;
        }
      }
    }
    if (last == null) throw FreeVoiceException('الخدمة ما رجّعت نتيجة.');
    return last;
  }

  /// The URL of the last audio file in [outputs] (the full result when the
  /// service also streams partial chunks).
  static String? lastFileUrl(List<dynamic> outputs) {
    for (final o in outputs.reversed) {
      if (o is Map<String, dynamic>) {
        final url = o['url'] as String?;
        if (url != null) return url;
        final path = o['path'] as String?;
        if (path != null) return '/file=$path';
      }
    }
    return null;
  }

  String _absolute(String url) {
    if (url.startsWith('http')) return url;
    if (url.startsWith('/file=')) return '$baseUrl${_prefix ?? ''}$url';
    return '$baseUrl$url';
  }

  static String _extension(String url) {
    final path = Uri.tryParse(url)?.path ?? url;
    final dot = path.lastIndexOf('.');
    if (dot == -1 || dot < path.lastIndexOf('/')) return 'wav';
    final ext = path.substring(dot + 1).toLowerCase();
    return ext.length <= 4 ? ext : 'wav';
  }

  void close() => _client.close();
}

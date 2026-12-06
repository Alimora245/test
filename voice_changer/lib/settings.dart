import 'package:shared_preferences/shared_preferences.dart';

/// Which service turns your voice into the other voice.
enum VoiceService {
  /// Free Seed-VC demo on Hugging Face: needs only a short sample.
  free,

  /// ElevenLabs: paid, best quality.
  elevenLabs,
}

/// Saved settings.
class Settings {
  Settings._(this._prefs);

  static Future<Settings> load() async =>
      Settings._(await SharedPreferences.getInstance());

  final SharedPreferences _prefs;

  VoiceService get service =>
      _prefs.getString('service') == 'elevenlabs' ? VoiceService.elevenLabs : VoiceService.free;
  set service(VoiceService value) {
    _prefs.setString('service', value == VoiceService.elevenLabs ? 'elevenlabs' : 'free');
  }

  // ------------------------------------------------------------ free service

  /// Saved copy of the sample of the target voice.
  String? get referencePath => _prefs.getString('reference_path');
  String? get referenceName => _prefs.getString('reference_name');

  void setReference(String path, String name) {
    _prefs.setString('reference_path', path);
    _prefs.setString('reference_name', name);
  }

  /// The user confirmed the owner of the sample voice agrees.
  bool get consent => _prefs.getBool('consent') ?? false;
  set consent(bool value) {
    _prefs.setBool('consent', value);
  }

  String get spaceUrl => _prefs.getString('space_url') ?? '';
  set spaceUrl(String value) {
    _prefs.setString('space_url', value.trim());
  }

  String get hfToken => _prefs.getString('hf_token') ?? '';
  set hfToken(String value) {
    _prefs.setString('hf_token', value.trim());
  }

  // ------------------------------------------------------------- ElevenLabs

  String get apiKey => _prefs.getString('api_key') ?? '';
  set apiKey(String value) {
    _prefs.setString('api_key', value.trim());
  }

  String? get voiceId => _prefs.getString('voice_id');
  String? get voiceName => _prefs.getString('voice_name');

  void setVoice(String id, String name) {
    _prefs.setString('voice_id', id);
    _prefs.setString('voice_name', name);
  }
}

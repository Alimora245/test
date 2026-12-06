import 'package:shared_preferences/shared_preferences.dart';

/// Saved settings: the ElevenLabs key and the chosen voice.
class Settings {
  Settings._(this._prefs);

  static Future<Settings> load() async =>
      Settings._(await SharedPreferences.getInstance());

  final SharedPreferences _prefs;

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

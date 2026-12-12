import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Saved settings.
class Settings {
  Settings._(this._prefs);

  static Future<Settings> load() async =>
      Settings._(await SharedPreferences.getInstance());

  final SharedPreferences _prefs;

  // ------------------------------------------------------------ appearance

  ThemeMode get themeMode => switch (_prefs.getString('theme')) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
  set themeMode(ThemeMode value) {
    _prefs.setString('theme', value.name);
  }

  /// "ar", "en", or null to follow the device.
  String? get languageCode => _prefs.getString('language');
  set languageCode(String? value) {
    if (value == null) {
      _prefs.remove('language');
    } else {
      _prefs.setString('language', value);
    }
  }

  // ----------------------------------------------------------------- voice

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
}

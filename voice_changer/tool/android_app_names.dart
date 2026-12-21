// Writes the app's name in every language as Android string resources, so
// the launcher shows the name in the phone's language. Run from voice_changer/
// after `flutter create`:  dart run tool/android_app_names.dart
import 'dart:io';

import 'package:voice_changer/l10n/translations.dart';

/// Android folder suffixes for codes Android spells differently.
const _aliases = {
  'fil': ['fil', 'tl'],
  'id': ['id', 'in'],
};

String _escape(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll("'", r"\'")
    .replaceAll('"', r'\"');

void _write(String folder, String name) {
  final dir = Directory('android/app/src/main/res/$folder')..createSync(recursive: true);
  File('${dir.path}/strings.xml').writeAsStringSync(
    '<?xml version="1.0" encoding="utf-8"?>\n'
    '<resources>\n'
    '    <string name="app_name">${_escape(name)}</string>\n'
    '</resources>\n',
  );
}

void main() {
  // Default (any language the app doesn't have): English.
  _write('values', translations['en']!['appTitle']!);
  for (final entry in translations.entries) {
    for (final code in _aliases[entry.key] ?? [entry.key]) {
      _write('values-$code', entry.value['appTitle']!);
    }
  }
  final manifest = File('android/app/src/main/AndroidManifest.xml');
  manifest.writeAsStringSync(manifest
      .readAsStringSync()
      .replaceFirst(RegExp(r'android:label="[^"]*"'), 'android:label="@string/app_name"'));
  stdout.writeln('App name written for ${translations.length} languages.');
}

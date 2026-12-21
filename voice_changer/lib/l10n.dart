import 'package:flutter/widgets.dart';

import 'free_voice.dart';
import 'l10n/translations.dart';
import 'media_tools.dart';

export 'l10n/translations.dart' show languageNames;

/// All the app's text in the user's language. Texts live in
/// `l10n/translations.dart`; a missing text falls back to English.
class S {
  const S(this.code);

  /// Language code, e.g. "ar".
  final String code;

  static final supported = [for (final c in languageNames.keys) Locale(c)];

  static S of(BuildContext context) => S(Localizations.localeOf(context).languageCode);

  /// The supported language for a device locale, or English.
  static Locale resolve(Locale? device) {
    var c = device?.languageCode ?? 'en';
    if (c == 'tl') c = 'fil'; // Tagalog devices
    return Locale(languageNames.containsKey(c) ? c : 'en');
  }

  String _t(String key) => translations[code]?[key] ?? translations['en']![key]!;

  /// Digits as the language writes them.
  String _number(int n) {
    const digits = {'ar': '٠١٢٣٤٥٦٧٨٩', 'fa': '۰۱۲۳۴۵۶۷۸۹', 'bn': '০১২৩৪৫৬৭৮৯'};
    final d = digits[code];
    if (d == null) return '$n';
    return '$n'.split('').map((c) => d[int.parse(c)]).join();
  }

  String get languageName => languageNames[code] ?? code;

  String get appTitle => _t('appTitle');
  String get tagline => _t('tagline');
  String get settings => _t('settings');
  String get language => _t('language');
  String get theme => _t('theme');
  String get themeSystem => _t('themeSystem');
  String get themeLight => _t('themeLight');
  String get themeDark => _t('themeDark');
  String get languageSystem => _t('languageSystem');
  String get searchLanguage => _t('searchLanguage');
  String get stepVoice => _t('stepVoice');
  String get voiceHelp => _t('voiceHelp');
  String get noSample => _t('noSample');
  String get pickSample => _t('pickSample');
  String get changeSample => _t('changeSample');
  String get consent => _t('consent');
  String get advanced => _t('advanced');
  String get hfToken => _t('hfToken');
  String get hfTokenHelp => _t('hfTokenHelp');
  String get serviceUrl => _t('serviceUrl');
  String get serviceUrlHelp => _t('serviceUrlHelp');
  String get stepVideo => _t('stepVideo');
  String get fromGallery => _t('fromGallery');
  String get recordVideo => _t('recordVideo');
  String get videoHelp => _t('videoHelp');
  String get stepConvert => _t('stepConvert');
  String get convert => _t('convert');
  String get needSample => _t('needSample');
  String get needConsent => _t('needConsent');
  String get needVideo => _t('needVideo');
  String get extracting => _t('extracting');
  String get converting => _t('converting');
  String get merging => _t('merging');
  String stepOf(int n) => _t('stepOf').replaceAll('{n}', _number(n));
  String get done => _t('done');
  String get save => _t('save');
  String get saved => _t('saved');
  String get savedMessage => _t('savedMessage');
  String get saveFailed => _t('saveFailed');
  String get newVideo => _t('newVideo');
  String get noInternet => _t('noInternet');
  String unknownError(Object e) => _t('unknownError').replaceAll('{e}', '$e');

  String freeVoiceError(FreeVoiceError e) => _t(switch (e) {
        FreeVoiceError.asleep => 'errAsleep',
        FreeVoiceError.unreachable => 'errUnreachable',
        FreeVoiceError.noEndpoint => 'errNoEndpoint',
        FreeVoiceError.upload => 'errUpload',
        FreeVoiceError.rejected => 'errRejected',
        FreeVoiceError.noAudio => 'errNoAudio',
        FreeVoiceError.download => 'errDownload',
        FreeVoiceError.quota => 'errQuota',
        FreeVoiceError.serviceError => 'errService',
        FreeVoiceError.noResult => 'errNoResult',
      });

  String mediaError(MediaError e) => _t(switch (e) {
        MediaError.extract => 'errExtract',
        MediaError.merge => 'errMerge',
      });
}

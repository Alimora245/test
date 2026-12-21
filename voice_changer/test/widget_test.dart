import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:voice_changer/l10n/translations.dart';
import 'package:voice_changer/main.dart';
import 'package:voice_changer/settings.dart';

void main() {
  Future<Settings> load(WidgetTester tester, Map<String, Object> values) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'seen_intro': true, ...values});
    return (await tester.runAsync(Settings.load))!;
  }

  bool convertEnabled(WidgetTester tester) =>
      tester.widget<GlowButton>(find.byKey(const ValueKey('convert'), skipOffstage: false)).onPressed !=
      null;

  String missing(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const ValueKey('missing'), skipOffstage: false)).data!;

  testWidgets('Arabic: asks for a voice sample first', (tester) async {
    final settings = await load(tester, {'language': 'ar', 'mode': 'ai'});
    await tester.pumpWidget(VoiceChangerApp(settings: settings));
    await tester.pump();

    expect(find.text('مغيّر الصوت'), findsOneWidget);
    expect(find.text('لم تختر تسجيلاً بعد', skipOffstage: false), findsOneWidget);
    expect(missing(tester), 'اختر تسجيل الصوت في الخطوة ١.');
    expect(convertEnabled(tester), isFalse);
    expect(Directionality.of(tester.element(find.byType(GlowButton))), TextDirection.rtl);
  });

  testWidgets('a sample needs consent, then a video', (tester) async {
    final settings = await load(tester, {
      'language': 'ar',
      'mode': 'ai',
      'reference_path': '/data/reference.m4a',
      'reference_name': 'uncle.m4a',
    });
    await tester.pumpWidget(VoiceChangerApp(settings: settings));
    await tester.pump();

    expect(find.text('uncle.m4a', skipOffstage: false), findsOneWidget);
    expect(missing(tester), 'أكّد موافقة صاحب الصوت في الخطوة ١.');

    await tester.ensureVisible(find.byKey(const ValueKey('consent')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('consent')));
    await tester.pump();
    expect(settings.consent, isTrue);
    expect(missing(tester), 'اختر فيديو في الخطوة ٢.');
    expect(convertEnabled(tester), isFalse);
  });

  testWidgets('English on a non-Arabic device; the language list switches and searches',
      (tester) async {
    final settings = await load(tester, {});
    await tester.pumpWidget(VoiceChangerApp(settings: settings));
    await tester.pump();

    expect(find.text('Voice Changer'), findsOneWidget);
    expect(missing(tester), 'Choose an effect in step 1.');

    await tester.tap(find.byKey(const ValueKey('language-button')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byKey(const ValueKey('language-search')), 'deu');
    await tester.pump();
    expect(find.byKey(const ValueKey('lang-de')), findsOneWidget);
    expect(find.byKey(const ValueKey('lang-fr')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('lang-de')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(settings.languageCode, 'de');
    expect(find.text('Stimmenwandler'), findsOneWidget);
  });

  testWidgets('every language shows the whole screen without overflow', (tester) async {
    for (final (code, mode) in [
      for (final c in languageNames.keys) for (final m in ['fx', 'ai']) (c, m),
    ]) {
      final settings = await load(tester, {'language': code, 'mode': mode});
      await tester.pumpWidget(VoiceChangerApp(key: ValueKey('$code-$mode'), settings: settings));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: code);
      expect(find.text(translations[code]!['appTitle']!), findsWidgets, reason: code);
      final rtl = const {'ar', 'fa', 'ur'}.contains(code);
      expect(Directionality.of(tester.element(find.byType(GlowButton))),
          rtl ? TextDirection.rtl : TextDirection.ltr,
          reason: code);
    }
  });

  test('every language has every text', () {
    final keys = translations['en']!.keys.toSet();
    for (final entry in translations.entries) {
      expect(entry.value.keys.toSet(), keys, reason: entry.key);
      for (final v in entry.value.values) {
        expect(v.trim(), isNotEmpty, reason: entry.key);
      }
    }
    expect(translations.keys.toSet(), languageNames.keys.toSet());
  });

  testWidgets('theme button switches between light and dark', (tester) async {
    final settings = await load(tester, {'theme': 'light'});
    await tester.pumpWidget(VoiceChangerApp(settings: settings));
    await tester.pump();
    expect(Theme.of(tester.element(find.byType(GlowButton))).brightness, Brightness.light);

    await tester.tap(find.byKey(const ValueKey('theme-toggle')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(settings.themeMode, ThemeMode.dark);
    expect(Theme.of(tester.element(find.byType(GlowButton))).brightness, Brightness.dark);
  });

  testWidgets('settings sheet picks language and theme', (tester) async {
    final settings = await load(tester, {'language': 'en'});
    await tester.pumpWidget(VoiceChangerApp(settings: settings));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('settings')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Dark'));
    await tester.pump();
    expect(settings.themeMode, ThemeMode.dark);

    await tester.tap(find.byKey(const ValueKey('settings-language')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const ValueKey('lang-system')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(settings.languageCode, isNull);
  });

  testWidgets('effects: pick one, then a video', (tester) async {
    final settings = await load(tester, {'language': 'en'});
    await tester.pumpWidget(VoiceChangerApp(settings: settings));
    await tester.pump();

    expect(find.byKey(const ValueKey('fx-robot')), findsOneWidget);
    expect(find.byKey(const ValueKey('consent')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('fx-robot')));
    await tester.pump();
    expect(settings.effect, 'robot');
    expect(missing(tester), 'Choose a video in step 2.');
    expect(convertEnabled(tester), isFalse);

    await tester.ensureVisible(find.byKey(const ValueKey('denoise')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('denoise')));
    await tester.pump();
    expect(settings.denoise, isTrue);
  });

  testWidgets('switching to AI voice asks for a sample', (tester) async {
    final settings = await load(tester, {'language': 'en', 'effect': 'echo'});
    await tester.pumpWidget(VoiceChangerApp(settings: settings));
    await tester.pump();
    expect(missing(tester), 'Choose a video in step 2.');

    await tester.tap(find.byKey(const ValueKey('mode-ai')));
    await tester.pump();
    expect(settings.aiMode, isTrue);
    expect(missing(tester), 'Choose a voice recording in step 1.');
    expect(find.byKey(const ValueKey('fx-echo')), findsNothing);
  });

  testWidgets('the intro shows once, page by page', (tester) async {
    final settings = await load(tester, {'language': 'en', 'seen_intro': false});
    await tester.pumpWidget(VoiceChangerApp(settings: settings));
    await tester.pump();

    expect(find.text('Change your voice'), findsOneWidget);
    expect(find.byKey(const ValueKey('convert')), findsNothing);
    for (final title in ['Two ways', 'Respect voices']) {
      await tester.tap(find.byKey(const ValueKey('intro-next')));
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
    }
    expect(find.text("Let's start"), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('intro-next')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(settings.seenIntro, isTrue);
    expect(find.byKey(const ValueKey('convert'), skipOffstage: false), findsOneWidget);
  });

  testWidgets('the intro can be skipped and shown again from settings', (tester) async {
    final settings = await load(tester, {'language': 'en', 'seen_intro': false});
    await tester.pumpWidget(VoiceChangerApp(settings: settings));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('intro-skip')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(settings.seenIntro, isTrue);

    await tester.tap(find.byKey(const ValueKey('settings')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.ensureVisible(find.byKey(const ValueKey('show-intro')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('show-intro')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(settings.seenIntro, isFalse);
    expect(find.byKey(const ValueKey('intro-next')), findsOneWidget);
  });

  testWidgets('settings shows the privacy note', (tester) async {
    final settings = await load(tester, {'language': 'en'});
    await tester.pumpWidget(VoiceChangerApp(settings: settings));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('settings')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.ensureVisible(find.byKey(const ValueKey('privacy')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('privacy')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('privacy-text')), findsOneWidget);
  });

  testWidgets('My videos starts empty', (tester) async {
    final settings = await load(tester, {'language': 'en'});
    await tester.pumpWidget(VoiceChangerApp(settings: settings));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('history-button')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('history-empty')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

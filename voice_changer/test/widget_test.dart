import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:voice_changer/main.dart';
import 'package:voice_changer/settings.dart';

void main() {
  Future<Settings> load(WidgetTester tester, Map<String, Object> values) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(values);
    return (await tester.runAsync(Settings.load))!;
  }

  bool convertEnabled(WidgetTester tester) =>
      tester.widget<GlowButton>(find.byKey(const ValueKey('convert'), skipOffstage: false)).onPressed !=
      null;

  String missing(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const ValueKey('missing'), skipOffstage: false)).data!;

  testWidgets('Arabic: asks for a voice sample first', (tester) async {
    final settings = await load(tester, {'language': 'ar'});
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
      'reference_path': '/data/reference.m4a',
      'reference_name': 'uncle.m4a',
    });
    await tester.pumpWidget(VoiceChangerApp(settings: settings));
    await tester.pump();

    expect(find.text('uncle.m4a', skipOffstage: false), findsOneWidget);
    expect(missing(tester), 'أكّد موافقة صاحب الصوت في الخطوة ١.');

    await tester.tap(find.byKey(const ValueKey('consent')));
    await tester.pump();
    expect(settings.consent, isTrue);
    expect(missing(tester), 'اختر فيديو في الخطوة ٢.');
    expect(convertEnabled(tester), isFalse);
  });

  testWidgets('English on a non-Arabic device, and the language button switches', (tester) async {
    final settings = await load(tester, {});
    await tester.pumpWidget(VoiceChangerApp(settings: settings));
    await tester.pump();

    expect(find.text('Voice Changer'), findsOneWidget);
    expect(missing(tester), 'Choose a voice recording in step 1.');

    await tester.tap(find.byKey(const ValueKey('language-toggle')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(settings.languageCode, 'ar');
    expect(find.text('مغيّر الصوت'), findsOneWidget);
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

    await tester.tap(find.text('Device'));
    await tester.pump();
    expect(settings.languageCode, isNull);
  });
}

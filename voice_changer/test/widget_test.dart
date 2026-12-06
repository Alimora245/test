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
      tester.widget<ButtonStyleButton>(find.byKey(const ValueKey('convert'), skipOffstage: false)).enabled;

  testWidgets('starts on the free service and asks for a voice sample', (tester) async {
    final settings = await load(tester, {});
    await tester.pumpWidget(VoiceChangerApp(settings: settings));

    expect(settings.service, VoiceService.free);
    expect(find.text('ما اخترت تسجيل بعد', skipOffstage: false), findsOneWidget);
    expect(find.text('اختر تسجيل لصوت خالك في الخطوة ١.', skipOffstage: false), findsOneWidget);
    expect(convertEnabled(tester), isFalse);
  });

  testWidgets('free service with a sample needs consent, then a video', (tester) async {
    final settings = await load(tester, {
      'reference_path': '/data/reference.m4a',
      'reference_name': 'uncle.m4a',
    });
    await tester.pumpWidget(VoiceChangerApp(settings: settings));

    expect(find.text('التسجيل: uncle.m4a', skipOffstage: false), findsOneWidget);
    expect(find.text('أكّد موافقة صاحب الصوت في الخطوة ١.', skipOffstage: false), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('consent')));
    await tester.pump();
    expect(settings.consent, isTrue);
    expect(find.text('اختر فيديو في الخطوة ٢.', skipOffstage: false), findsOneWidget);
    expect(convertEnabled(tester), isFalse);
  });

  testWidgets('switching to ElevenLabs asks for the API key', (tester) async {
    final settings = await load(tester, {});
    await tester.pumpWidget(VoiceChangerApp(settings: settings));

    await tester.tap(find.text('ElevenLabs (مدفوع)'));
    await tester.pump();
    expect(settings.service, VoiceService.elevenLabs);
    expect(find.text('اكتب مفتاح API في الخطوة ١.', skipOffstage: false), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('api-key')), '  abc  ');
    await tester.pump();
    expect(settings.apiKey, 'abc');
    expect(find.text('اختر أو استنسخ الصوت في الخطوة ١.', skipOffstage: false), findsOneWidget);
  });

  testWidgets('ElevenLabs with key and voice only needs a video', (tester) async {
    final settings = await load(tester, {
      'service': 'elevenlabs',
      'api_key': 'abc',
      'voice_id': 'v1',
      'voice_name': 'خالي',
    });
    await tester.pumpWidget(VoiceChangerApp(settings: settings));

    expect(find.text('الصوت: خالي', skipOffstage: false), findsOneWidget);
    expect(find.text('اختر فيديو في الخطوة ٢.', skipOffstage: false), findsOneWidget);
    expect(convertEnabled(tester), isFalse);
  });
}

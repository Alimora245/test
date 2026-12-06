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
      tester.widget<ButtonStyleButton>(find.byKey(const ValueKey('convert'))).enabled;

  testWidgets('first launch asks for the API key', (tester) async {
    final settings = await load(tester, {});
    await tester.pumpWidget(VoiceChangerApp(settings: settings));

    expect(find.text('ما اخترت صوت بعد'), findsOneWidget);
    expect(find.text('اكتب مفتاح API في الخطوة ١.'), findsOneWidget);
    expect(convertEnabled(tester), isFalse);

    await tester.enterText(find.byKey(const ValueKey('api-key')), '  abc  ');
    await tester.pump();
    expect(settings.apiKey, 'abc');
    expect(find.text('اختر أو استنسخ الصوت في الخطوة ١.'), findsOneWidget);
  });

  testWidgets('with key and voice it only needs a video', (tester) async {
    final settings = await load(tester, {
      'api_key': 'abc',
      'voice_id': 'v1',
      'voice_name': 'خالي',
    });
    await tester.pumpWidget(VoiceChangerApp(settings: settings));

    expect(find.text('الصوت: خالي'), findsOneWidget);
    expect(find.text('اختر فيديو في الخطوة ٢.'), findsOneWidget);
    expect(convertEnabled(tester), isFalse);
  });
}

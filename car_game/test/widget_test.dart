import 'package:car_game/main.dart';
import 'package:car_game/profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<Profile> loadProfile(WidgetTester tester, Map<String, Object> values) async {
    // Run at a typical phone size (360 x 780 logical pixels).
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(values);
    return (await tester.runAsync(Profile.load))!;
  }

  String textOf(WidgetTester tester, String key) =>
      tester.widget<Text>(find.byKey(ValueKey(key))).data!;

  Future<void> frames(WidgetTester tester, int count) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  testWidgets('start, hold gas and the car speeds up', (tester) async {
    final profile = await loadProfile(tester, {});
    await tester.pumpWidget(CarGameApp(profile: profile, seed: 1, trafficCount: 0));

    await tester.tap(find.text('ابدأ القيادة'));
    await tester.pump();
    expect(textOf(tester, 'speed'), '0 كم/س');

    final gas = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('gas'))),
    );
    await frames(tester, 60);
    await gas.up();
    await tester.pump(const Duration(milliseconds: 16));
    expect(textOf(tester, 'speed'), isNot('0 كم/س'));

    // Switching camera keeps the game running.
    await tester.tap(find.byKey(const ValueKey('camera')));
    await frames(tester, 5);
    expect(tester.takeException(), isNull);
  });

  testWidgets('buy a car in the showroom', (tester) async {
    final profile = await loadProfile(tester, {'money': 5000});
    await tester.pumpWidget(CarGameApp(profile: profile, seed: 1, trafficCount: 0));

    await tester.tap(find.text('المعرض'));
    await tester.pump();
    expect(textOf(tester, 'panel-money'), '\$5000');

    final buy = find.byKey(const ValueKey('buy-sedan'));
    await tester.ensureVisible(buy);
    await tester.tap(buy);
    await tester.pump();

    expect(textOf(tester, 'panel-money'), '\$3500');
    expect(profile.selected.id, 'sedan');
  });

  testWidgets('start a mission from the missions panel', (tester) async {
    final profile = await loadProfile(tester, {});
    await tester.pumpWidget(CarGameApp(profile: profile, seed: 1, trafficCount: 0));

    await tester.tap(find.text('المهام'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('start-delivery')));
    await frames(tester, 3);

    expect(find.byKey(const ValueKey('mission-progress')), findsOneWidget);
  });
}

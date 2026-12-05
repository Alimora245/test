import 'package:car_game/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String speedText(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const ValueKey('speed'))).data!;

  testWidgets('start, hold gas and the car speeds up', (tester) async {
    await tester.pumpWidget(const CarGameApp(seed: 1));
    expect(find.text('ابدأ القيادة'), findsOneWidget);

    await tester.tap(find.text('ابدأ القيادة'));
    await tester.pump();
    expect(find.text('ابدأ القيادة'), findsNothing);
    expect(speedText(tester), '0 كم/س');

    final gas = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('gas'))),
    );
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gas.up();
    await tester.pump(const Duration(milliseconds: 16));

    expect(speedText(tester), isNot('0 كم/س'));
  });
}

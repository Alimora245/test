import 'package:calculator/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String displayText(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const ValueKey('display'))).data!;

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.byKey(ValueKey('key-$label')));
    await tester.pump();
  }

  testWidgets('computes 12 + 3 = 15 by tapping buttons', (tester) async {
    await tester.pumpWidget(const CalculatorApp());
    expect(displayText(tester), '0');

    await tap(tester, '1');
    await tap(tester, '2');
    await tap(tester, '+');
    await tap(tester, '3');
    expect(displayText(tester), '3');

    await tap(tester, '=');
    expect(displayText(tester), '15');

    await tap(tester, 'C');
    expect(displayText(tester), '0');
  });
}

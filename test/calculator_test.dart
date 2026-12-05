import 'package:calculator/calculator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Calculator calc;

  setUp(() => calc = Calculator());

  void digits(String s) {
    for (final ch in s.split('')) {
      if (ch == '.') {
        calc.inputDecimal();
      } else {
        calc.inputDigit(int.parse(ch));
      }
    }
  }

  test('starts at 0', () {
    expect(calc.display, '0');
    expect(calc.history, '');
  });

  test('enters numbers and ignores leading zeros', () {
    digits('0012');
    expect(calc.display, '12');
  });

  test('adds two numbers', () {
    digits('12');
    calc.setOperation(Operation.add);
    expect(calc.history, '12 +');
    digits('3');
    calc.evaluate();
    expect(calc.display, '15');
    expect(calc.history, '');
  });

  test('chains operations left to right', () {
    digits('2');
    calc.setOperation(Operation.add);
    digits('3');
    calc.setOperation(Operation.multiply);
    expect(calc.display, '5');
    digits('4');
    calc.evaluate();
    expect(calc.display, '20');
  });

  test('replaces an operator pressed twice', () {
    digits('9');
    calc.setOperation(Operation.add);
    calc.setOperation(Operation.subtract);
    digits('4');
    calc.evaluate();
    expect(calc.display, '5');
  });

  test('hides floating point noise', () {
    digits('0.1');
    calc.setOperation(Operation.add);
    digits('0.2');
    calc.evaluate();
    expect(calc.display, '0.3');
  });

  test('divides and shows decimals', () {
    digits('10');
    calc.setOperation(Operation.divide);
    digits('4');
    calc.evaluate();
    expect(calc.display, '2.5');
  });

  test('division by zero shows an error until cleared or new input', () {
    digits('5');
    calc.setOperation(Operation.divide);
    digits('0');
    calc.evaluate();
    expect(calc.display, 'Error');
    expect(calc.hasError, isTrue);
    digits('7');
    expect(calc.display, '7');
    expect(calc.hasError, isFalse);
  });

  test('only one decimal point', () {
    digits('1.2.3');
    expect(calc.display, '1.23');
  });

  test('toggles sign', () {
    digits('8');
    calc.toggleSign();
    expect(calc.display, '-8');
    calc.toggleSign();
    expect(calc.display, '8');
  });

  test('percent of operand is used by the next operation', () {
    digits('50');
    calc.setOperation(Operation.add);
    digits('10');
    calc.percent();
    expect(calc.display, '0.1');
    calc.evaluate();
    expect(calc.display, '50.1');
  });

  test('backspace removes the last digit', () {
    digits('123');
    calc.backspace();
    expect(calc.display, '12');
    calc.backspace();
    calc.backspace();
    expect(calc.display, '0');
  });

  test('new digits after = start a new number', () {
    digits('2');
    calc.setOperation(Operation.add);
    digits('2');
    calc.evaluate();
    digits('7');
    expect(calc.display, '7');
  });

  test('clear resets everything', () {
    digits('4');
    calc.setOperation(Operation.multiply);
    digits('3');
    calc.clear();
    expect(calc.display, '0');
    expect(calc.history, '');
  });
}

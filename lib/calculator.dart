/// The arithmetic operations the calculator supports.
enum Operation {
  add('+'),
  subtract('−'),
  multiply('×'),
  divide('÷');

  const Operation(this.symbol);

  /// The symbol shown on the button and in the history line.
  final String symbol;
}

/// Calculator state and logic, kept free of Flutter so it is easy to test.
///
/// Works like a basic pocket calculator: operations are applied left to
/// right as they are entered (`2 + 3 × 4 =` gives 20).
class Calculator {
  static const int _maxDigits = 15;

  String _display = '0';
  double? _accumulator;
  Operation? _pendingOp;

  /// The next digit replaces the display instead of being appended.
  bool _startNew = true;

  /// An operator was pressed and no second operand has been entered yet.
  bool _awaitingOperand = false;

  bool _error = false;

  /// The text shown in the main display.
  String get display => _display;

  /// The pending part of the calculation, e.g. `12 +`. Empty when none.
  String get history => _pendingOp == null || _accumulator == null
      ? ''
      : '${_format(_accumulator!)} ${_pendingOp!.symbol}';

  /// Whether the calculator is showing an error (e.g. after dividing by 0).
  bool get hasError => _error;

  void inputDigit(int digit) {
    assert(digit >= 0 && digit <= 9);
    if (_error) clear();
    final d = digit.toString();
    _awaitingOperand = false;
    if (_startNew) {
      _display = d;
      _startNew = false;
      return;
    }
    if (_display == '0') {
      _display = d;
      return;
    }
    if (_display == '-0') {
      _display = '-$d';
      return;
    }
    if (_digitCount(_display) >= _maxDigits) return;
    _display += d;
  }

  void inputDecimal() {
    if (_error) clear();
    _awaitingOperand = false;
    if (_startNew) {
      _display = '0.';
      _startNew = false;
      return;
    }
    if (!_display.contains('.')) _display += '.';
  }

  void setOperation(Operation op) {
    if (_error) return;
    if (_pendingOp != null && !_awaitingOperand) {
      final result = _apply(_accumulator!, _currentValue, _pendingOp!);
      if (!_showResult(result)) return;
      _accumulator = result;
    } else if (_pendingOp == null) {
      _accumulator = _currentValue;
    }
    // If an operator was already pending with no operand, just swap it.
    _pendingOp = op;
    _startNew = true;
    _awaitingOperand = true;
  }

  void evaluate() {
    if (_error || _pendingOp == null) return;
    final result = _apply(_accumulator!, _currentValue, _pendingOp!);
    _pendingOp = null;
    _accumulator = null;
    _awaitingOperand = false;
    _startNew = true;
    _showResult(result);
  }

  void toggleSign() {
    if (_error) return;
    _display =
        _display.startsWith('-') ? _display.substring(1) : '-$_display';
    _awaitingOperand = false;
  }

  void percent() {
    if (_error) return;
    _showResult(_currentValue / 100);
    _awaitingOperand = false;
    _startNew = true;
  }

  void backspace() {
    if (_error || _startNew) return;
    _display = _display.substring(0, _display.length - 1);
    if (_display.isEmpty || _display == '-') _display = '0';
  }

  void clear() {
    _display = '0';
    _accumulator = null;
    _pendingOp = null;
    _startNew = true;
    _awaitingOperand = false;
    _error = false;
  }

  double get _currentValue {
    final text =
        _display.endsWith('.') ? _display.substring(0, _display.length - 1) : _display;
    return double.parse(text);
  }

  static double _apply(double a, double b, Operation op) {
    switch (op) {
      case Operation.add:
        return a + b;
      case Operation.subtract:
        return a - b;
      case Operation.multiply:
        return a * b;
      case Operation.divide:
        return b == 0 ? double.nan : a / b;
    }
  }

  /// Shows [value], or an error if it is not a finite number.
  /// Returns false on error.
  bool _showResult(double value) {
    if (value.isNaN || value.isInfinite) {
      _display = 'Error';
      _error = true;
      _accumulator = null;
      _pendingOp = null;
      _startNew = true;
      _awaitingOperand = false;
      return false;
    }
    _display = _format(value);
    return true;
  }

  static int _digitCount(String s) => s.replaceAll(RegExp(r'[^0-9]'), '').length;

  /// Formats a number without float noise (0.1 + 0.2 shows as 0.3).
  static String _format(double value) {
    if (value == value.truncateToDouble() && value.abs() < 1e15) {
      return value.toInt().toString();
    }
    var text = value.toStringAsPrecision(12);
    var exponent = '';
    final e = text.indexOf('e');
    if (e != -1) {
      exponent = text.substring(e);
      text = text.substring(0, e);
    }
    if (text.contains('.')) {
      text = text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    }
    return text + exponent;
  }
}

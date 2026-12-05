import 'package:flutter/material.dart';

import 'calculator.dart';

void main() => runApp(const CalculatorApp());

class CalculatorApp extends StatelessWidget {
  const CalculatorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Calculator',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blue,
          brightness: Brightness.dark,
          // Deep blue background.
          surface: const Color(0xFF0D2A5C),
        ),
        scaffoldBackgroundColor: const Color(0xFF0D2A5C),
        useMaterial3: true,
      ),
      home: const CalculatorScreen(),
    );
  }
}

class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({super.key});

  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

enum _Kind { digit, function, operation }

class _CalculatorScreenState extends State<CalculatorScreen> {
  final Calculator _calc = Calculator();

  void _press(VoidCallback action) => setState(action);

  @override
  Widget build(BuildContext context) {
    final rows = <List<_ButtonSpec>>[
      [
        _ButtonSpec('C', _Kind.function, _calc.clear),
        _ButtonSpec('±', _Kind.function, _calc.toggleSign),
        _ButtonSpec('%', _Kind.function, _calc.percent),
        _op(Operation.divide),
      ],
      [_digit(7), _digit(8), _digit(9), _op(Operation.multiply)],
      [_digit(4), _digit(5), _digit(6), _op(Operation.subtract)],
      [_digit(1), _digit(2), _digit(3), _op(Operation.add)],
      [
        _ButtonSpec('⌫', _Kind.function, _calc.backspace),
        _digit(0),
        _ButtonSpec('.', _Kind.digit, _calc.inputDecimal),
        _ButtonSpec('=', _Kind.operation, _calc.evaluate),
      ],
    ];

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Expanded(flex: 2, child: _Display(calc: _calc)),
              Expanded(
                flex: 5,
                child: Column(
                  children: [
                    for (final row in rows)
                      Expanded(
                        child: Row(
                          children: [
                            for (final spec in row)
                              Expanded(
                                child: _CalcButton(
                                  spec: spec,
                                  onPressed: () => _press(spec.action),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  _ButtonSpec _digit(int d) =>
      _ButtonSpec('$d', _Kind.digit, () => _calc.inputDigit(d));

  _ButtonSpec _op(Operation op) =>
      _ButtonSpec(op.symbol, _Kind.operation, () => _calc.setOperation(op));
}

class _ButtonSpec {
  const _ButtonSpec(this.label, this.kind, this.action);
  final String label;
  final _Kind kind;
  final VoidCallback action;
}

class _Display extends StatelessWidget {
  const _Display({required this.calc});
  final Calculator calc;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      alignment: Alignment.bottomRight,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            calc.history,
            key: const ValueKey('history'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 24, color: scheme.onSurfaceVariant),
          ),
          // Flexible + FittedBox shrinks the number to fit both the width
          // and the height left over on small screens.
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomRight,
              child: Text(
                calc.display,
                key: const ValueKey('display'),
                maxLines: 1,
                style: TextStyle(
                  fontSize: 72,
                  fontWeight: FontWeight.w300,
                  color: calc.hasError ? scheme.error : scheme.onSurface,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CalcButton extends StatelessWidget {
  const _CalcButton({required this.spec, required this.onPressed});
  final _ButtonSpec spec;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (background, foreground) = switch (spec.kind) {
      _Kind.digit => (scheme.surfaceContainerHighest, scheme.onSurface),
      _Kind.function => (scheme.secondaryContainer, scheme.onSecondaryContainer),
      _Kind.operation => (scheme.primary, scheme.onPrimary),
    };

    return Padding(
      padding: const EdgeInsets.all(6),
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('key-${spec.label}'),
          onTap: onPressed,
          child: Center(
            child: Text(
              spec.label,
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w500,
                color: foreground,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

# Calculator

A small calculator app built with Flutter.

- Add, subtract, multiply and divide, applied left to right like a pocket calculator
- Decimals, ± (change sign), % and ⌫ (backspace)
- Shows the pending operation above the main display
- Hides floating-point noise (0.1 + 0.2 shows 0.3) and shows "Error" when you divide by zero

## Project layout

- `lib/calculator.dart`: calculator logic, plain Dart with no Flutter code
- `lib/main.dart`: the UI
- `test/calculator_test.dart`: unit tests for the logic
- `test/widget_test.dart`: tests that tap the buttons

## Getting started

The repo holds only the Dart sources. Generate the platform folders (android, ios, web and so on) once with:

```bash
flutter create . --project-name calculator
```

That only adds missing files and leaves the existing code alone. Then:

```bash
flutter pub get
flutter test
flutter run
```

## Car game

The `car_game/` folder holds a separate app: an open-world driving game. See [car_game/README.md](car_game/README.md).

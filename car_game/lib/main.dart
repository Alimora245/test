import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'world.dart';
import 'world_painter.dart';

void main() => runApp(const CarGameApp());

class CarGameApp extends StatelessWidget {
  const CarGameApp({super.key, this.seed});

  /// Fixes the generated city, for tests. Random when null.
  final int? seed;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Car World',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blue,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: DriveScreen(seed: seed),
    );
  }
}

class DriveScreen extends StatefulWidget {
  const DriveScreen({super.key, this.seed});

  final int? seed;

  @override
  State<DriveScreen> createState() => _DriveScreenState();
}

class _DriveScreenState extends State<DriveScreen>
    with SingleTickerProviderStateMixin {
  late final OpenWorld _world =
      OpenWorld(seed: widget.seed ?? math.Random().nextInt(1 << 30));
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _zoom = 0.75;
  bool _started = false;

  bool _left = false;
  bool _right = false;
  bool _gas = false;
  bool _brake = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    if (!_started) return;

    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    bool pressed(LogicalKeyboardKey a, LogicalKeyboardKey b) =>
        keys.contains(a) || keys.contains(b);

    final left = _left || pressed(LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.keyA);
    final right =
        _right || pressed(LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.keyD);
    final gas = _gas || pressed(LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.keyW);
    final brake =
        _brake || pressed(LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.keyS);

    _world.update(
      dt,
      throttle: (gas ? 1.0 : 0.0) - (brake ? 1.0 : 0.0),
      steer: (right ? 1.0 : 0.0) - (left ? 1.0 : 0.0),
    );

    // Zoom out a little at speed so you can see further ahead.
    final speedRatio = _world.car.speed.abs() / OpenWorld.maxRoadSpeed;
    final targetZoom = 0.75 - 0.25 * speedRatio;
    _zoom += (targetZoom - _zoom) * math.min(1.0, dt * 2);

    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final kmh = (_world.car.speed.abs() * 0.25).round();
    final crashed = _world.time - _world.lastCrashAt < 0.4;

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(painter: WorldPainter(_world, _zoom)),
          ),
          if (crashed)
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(color: Colors.red.withValues(alpha: 0.18)),
              ),
            ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _Chip(
                    icon: Icons.monetization_on,
                    iconColor: Colors.amber,
                    text: '${_world.coins}',
                    textKey: const ValueKey('coins'),
                  ),
                  _Chip(
                    icon: Icons.speed,
                    iconColor: Colors.lightBlueAccent,
                    text: '$kmh كم/س',
                    textKey: const ValueKey('speed'),
                  ),
                ],
              ),
            ),
          ),
          if (_started) _controls(),
          if (!_started) _StartOverlay(onStart: () => setState(() => _started = true)),
        ],
      ),
    );
  }

  Widget _controls() {
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _HoldButton(
                    key: const ValueKey('left'),
                    icon: Icons.arrow_back,
                    onChanged: (v) => _left = v,
                  ),
                  const SizedBox(width: 12),
                  _HoldButton(
                    key: const ValueKey('right'),
                    icon: Icons.arrow_forward,
                    onChanged: (v) => _right = v,
                  ),
                ],
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _HoldButton(
                    key: const ValueKey('gas'),
                    icon: Icons.arrow_upward,
                    color: Colors.green,
                    onChanged: (v) => _gas = v,
                  ),
                  const SizedBox(height: 12),
                  _HoldButton(
                    key: const ValueKey('brake'),
                    icon: Icons.arrow_downward,
                    color: Colors.red,
                    onChanged: (v) => _brake = v,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.icon,
    required this.iconColor,
    required this.text,
    required this.textKey,
  });

  final IconData icon;
  final Color iconColor;
  final String text;
  final Key textKey;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: iconColor, size: 22),
          const SizedBox(width: 6),
          Text(
            text,
            key: textKey,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

/// A round button that reports when it is pressed and released, so it can
/// be held down. Several can be held at once with different fingers.
class _HoldButton extends StatefulWidget {
  const _HoldButton({
    super.key,
    required this.icon,
    required this.onChanged,
    this.color = Colors.white,
  });

  final IconData icon;
  final ValueChanged<bool> onChanged;
  final Color color;

  @override
  State<_HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<_HoldButton> {
  bool _down = false;

  void _set(bool value) {
    if (_down == value) return;
    setState(() => _down = value);
    widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: widget.color.withValues(alpha: _down ? 0.55 : 0.25),
          border: Border.all(color: Colors.white54, width: 2),
        ),
        child: Icon(widget.icon, color: Colors.white, size: 36),
      ),
    );
  }
}

class _StartOverlay extends StatelessWidget {
  const _StartOverlay({required this.onStart});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: ColoredBox(
        color: Colors.black54,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.directions_car, size: 72, color: Colors.white),
                  const SizedBox(height: 12),
                  const Text(
                    'عالم السيارات',
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'تجوّل في المدينة بحرية واجمع العملات الذهبية',
                    style: TextStyle(fontSize: 18, color: Colors.white70),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '← → للتوجيه  •  ↑ بنزين  •  ↓ فرامل ورجوع',
                    style: TextStyle(fontSize: 16, color: Colors.white70),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: onStart,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                      child: Text('ابدأ القيادة', style: TextStyle(fontSize: 20)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

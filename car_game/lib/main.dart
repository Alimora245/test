import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'car_art.dart';
import 'cars.dart';
import 'missions.dart';
import 'profile.dart';
import 'world.dart';
import 'world_painter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final profile = await Profile.load();
  runApp(CarGameApp(profile: profile));
}

class CarGameApp extends StatelessWidget {
  const CarGameApp({
    super.key,
    required this.profile,
    this.seed,
    this.trafficCount = 14,
  });

  final Profile profile;

  /// Fixes the generated city, for tests. Random when null.
  final int? seed;
  final int trafficCount;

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
      home: GameScreen(profile: profile, seed: seed, trafficCount: trafficCount),
    );
  }
}

enum _Panel { none, menu, garage, missions, result }

class GameScreen extends StatefulWidget {
  const GameScreen({
    super.key,
    required this.profile,
    this.seed,
    this.trafficCount = 14,
  });

  final Profile profile;
  final int? seed;
  final int trafficCount;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen>
    with SingleTickerProviderStateMixin {
  late final math.Random _rnd = math.Random(widget.seed);
  late final OpenWorld _world = OpenWorld(
    seed: widget.seed ?? math.Random().nextInt(1 << 30),
    trafficCount: widget.trafficCount,
    model: _profile.selected,
  );
  late final Ticker _ticker;
  late List<Mission> _offers = generateMissions(_rnd, 0, 0);

  Profile get _profile => widget.profile;

  Duration _last = Duration.zero;
  double _zoom = 0.75;
  CameraMode _camera = CameraMode.chase;
  _Panel _panel = _Panel.menu;
  bool _started = false;

  Mission? _mission;
  Mission? _finished;
  int _lastCoins = 0;
  bool _braking = false;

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

    final driving = _panel == _Panel.none;
    var throttle = 0.0;
    var steer = 0.0;
    if (driving) {
      final keys = HardwareKeyboard.instance.logicalKeysPressed;
      bool key(LogicalKeyboardKey a, LogicalKeyboardKey b) =>
          keys.contains(a) || keys.contains(b);
      final left = _left || key(LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.keyA);
      final right = _right || key(LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.keyD);
      final gas = _gas || key(LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.keyW);
      final brake = _brake || key(LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.keyS);
      throttle = (gas ? 1.0 : 0.0) - (brake ? 1.0 : 0.0);
      steer = (right ? 1.0 : 0.0) - (left ? 1.0 : 0.0);
      _braking = brake;
    }

    _world.update(dt, throttle: throttle, steer: steer);

    final newCoins = _world.coins - _lastCoins;
    if (newCoins > 0) {
      _profile.money += newCoins * Profile.coinValue;
      _lastCoins = _world.coins;
    }

    final mission = _mission;
    if (driving && mission != null) {
      mission.update(_world, dt);
      if (mission.state != MissionState.active) _finishMission(mission);
    }

    // Zoom out a little at speed so you can see further ahead.
    final speedRatio = _world.car.speed.abs() / 760;
    final targetZoom = 0.8 - 0.3 * speedRatio;
    _zoom += (targetZoom - _zoom) * math.min(1.0, dt * 2);

    setState(() {});
  }

  void _finishMission(Mission mission) {
    if (mission.state == MissionState.success) {
      _profile.money += mission.reward;
      _profile.addMissionDone();
    }
    _finished = mission;
    _mission = null;
    _offers = generateMissions(_rnd, _world.car.x, _world.car.y);
    _releaseControls();
    _panel = _Panel.result;
  }

  void _releaseControls() {
    _left = _right = _gas = _brake = false;
  }

  void _open(_Panel panel) => setState(() {
        _releaseControls();
        _panel = panel;
      });

  void _drive() => setState(() {
        _started = true;
        _panel = _Panel.none;
      });

  void _startMission(Mission m) => setState(() {
        m.begin(_world);
        _mission = m;
        _started = true;
        _panel = _Panel.none;
      });

  List<Marker> _markers() {
    final m = _mission;
    if (m == null || m.type == MissionType.coins) return const [];
    return [
      for (var i = m.targetIndex; i < m.targets.length && i <= m.targetIndex + 1; i++)
        Marker(
          m.targets[i].$1,
          m.targets[i].$2,
          switch (m.type) {
            MissionType.delivery => i == 0 ? Colors.greenAccent : Colors.orangeAccent,
            _ => Colors.yellowAccent,
          },
          current: i == m.targetIndex,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final target = _mission?.target(_world);
    final kmh = (_world.car.speed.abs() * kmhPerUnit).round();
    final crashed = _world.time - _world.lastCrashAt < 0.4;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: WorldPainter(
                world: _world,
                zoom: _zoom,
                mode: _camera,
                playerColor: Color(_profile.paintFor(_world.model)),
                braking: _braking,
                target: target,
                markers: _markers(),
              ),
            ),
          ),
          if (crashed)
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(color: Colors.red.withValues(alpha: 0.18)),
              ),
            ),
          if (_panel == _Panel.none) ...[
            _hud(target, kmh),
            _controls(),
          ],
          if (_panel == _Panel.menu)
            _MenuPanel(
              money: _profile.money,
              missionsDone: _profile.missionsDone,
              started: _started,
              onDrive: _drive,
              onGarage: () => _open(_Panel.garage),
              onMissions: () => _open(_Panel.missions),
            ),
          if (_panel == _Panel.garage)
            _GaragePanel(
              profile: _profile,
              onClose: () => _open(_Panel.menu),
              onChanged: () => setState(() => _world.model = _profile.selected),
            ),
          if (_panel == _Panel.missions)
            _MissionsPanel(
              offers: _offers,
              active: _mission,
              onStart: _startMission,
              onRefresh: () => setState(
                () => _offers = generateMissions(_rnd, _world.car.x, _world.car.y),
              ),
              onCancelActive: () => setState(() => _mission = null),
              onClose: () => _open(_Panel.menu),
            ),
          if (_panel == _Panel.result && _finished != null)
            _ResultPanel(
              mission: _finished!,
              onOk: () => setState(() => _panel = _Panel.none),
            ),
        ],
      ),
    );
  }

  Widget _hud((double, double)? target, int kmh) {
    final mission = _mission;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _RoundIconButton(
                        key: const ValueKey('pause'),
                        icon: Icons.menu,
                        onTap: () => _open(_Panel.menu),
                      ),
                      const SizedBox(width: 8),
                      _Chip(
                        icon: Icons.attach_money,
                        iconColor: Colors.greenAccent,
                        text: '${_profile.money}',
                        textKey: const ValueKey('money'),
                      ),
                    ],
                  ),
                  if (mission != null) ...[
                    const SizedBox(height: 8),
                    _MissionHud(
                      mission: mission,
                      onCancel: () => setState(() => _mission = null),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                SizedBox(
                  width: 110,
                  height: 110,
                  child: CustomPaint(
                    painter: MinimapPainter(
                      world: _world,
                      rotate: _camera == CameraMode.chase,
                      target: target,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _Chip(
                  icon: Icons.speed,
                  iconColor: Colors.lightBlueAccent,
                  text: '$kmh كم/س',
                  textKey: const ValueKey('speed'),
                ),
                const SizedBox(height: 8),
                _RoundIconButton(
                  key: const ValueKey('camera'),
                  icon: _camera == CameraMode.chase ? Icons.videocam : Icons.map,
                  onTap: () => setState(
                    () => _camera = _camera == CameraMode.chase
                        ? CameraMode.topDown
                        : CameraMode.chase,
                  ),
                ),
              ],
            ),
          ],
        ),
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

// ------------------------------------------------------------------- HUD bits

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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: iconColor, size: 20),
          const SizedBox(width: 4),
          Text(
            text,
            key: textKey,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({super.key, required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black54,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(9),
          child: Icon(icon, color: Colors.white, size: 24),
        ),
      ),
    );
  }
}

class _MissionHud extends StatelessWidget {
  const _MissionHud({required this.mission, required this.onCancel});

  final Mission mission;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final seconds = mission.timeLeft.ceil();
    final time = '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    return Container(
      constraints: const BoxConstraints(maxWidth: 260),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.amber.withValues(alpha: 0.6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  mission.title,
                  style: const TextStyle(
                    color: Colors.amber,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                Text(
                  mission.progressText,
                  key: const ValueKey('mission-progress'),
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                ),
                Text(
                  '⏱ $time',
                  style: TextStyle(
                    color: seconds <= 10 ? Colors.redAccent : Colors.white70,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onCancel,
            icon: const Icon(Icons.close, size: 18, color: Colors.white70),
            tooltip: 'إلغاء المهمة',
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

// ---------------------------------------------------------------- panels

/// Dark full-screen backdrop for menus, laid out right-to-left for Arabic.
class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: ColoredBox(
          color: Colors.black.withValues(alpha: 0.7),
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Padding(padding: const EdgeInsets.all(16), child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PanelHeader extends StatelessWidget {
  const _PanelHeader({required this.title, required this.onClose, this.trailing});

  final String title;
  final VoidCallback onClose;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          onPressed: onClose,
          icon: const Icon(Icons.arrow_forward),
          tooltip: 'رجوع',
        ),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

class _MoneyLabel extends StatelessWidget {
  const _MoneyLabel(this.money);

  final int money;

  @override
  Widget build(BuildContext context) {
    return Text(
      '\$$money',
      key: const ValueKey('panel-money'),
      style: const TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.bold,
        color: Colors.greenAccent,
      ),
    );
  }
}

class _MenuPanel extends StatelessWidget {
  const _MenuPanel({
    required this.money,
    required this.missionsDone,
    required this.started,
    required this.onDrive,
    required this.onGarage,
    required this.onMissions,
  });

  final int money;
  final int missionsDone;
  final bool started;
  final VoidCallback onDrive;
  final VoidCallback onGarage;
  final VoidCallback onMissions;

  @override
  Widget build(BuildContext context) {
    Widget button(String label, IconData icon, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: SizedBox(
            width: 280,
            child: FilledButton.icon(
              onPressed: onTap,
              icon: Icon(icon),
              label: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(label, style: const TextStyle(fontSize: 20)),
              ),
            ),
          ),
        );

    return _Backdrop(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.directions_car, size: 72, color: Colors.white),
            const Text(
              'عالم السيارات',
              style: TextStyle(fontSize: 34, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            const Text(
              'تجوّل في المدينة، اجمع الفلوس، نفّذ المهام واشترِ سيارات جديدة',
              style: TextStyle(fontSize: 16, color: Colors.white70),
            ),
            const SizedBox(height: 12),
            _MoneyLabel(money),
            Text(
              'المهام المنجزة: $missionsDone',
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 16),
            button(started ? 'كمّل القيادة' : 'ابدأ القيادة', Icons.play_arrow, onDrive),
            button('المعرض', Icons.garage, onGarage),
            button('المهام', Icons.flag, onMissions),
            const SizedBox(height: 12),
            const Text(
              '← → للتوجيه  •  ↑ بنزين  •  ↓ فرامل ورجوع',
              style: TextStyle(fontSize: 14, color: Colors.white54),
            ),
          ],
        ),
      ),
    );
  }
}

class _GaragePanel extends StatefulWidget {
  const _GaragePanel({
    required this.profile,
    required this.onClose,
    required this.onChanged,
  });

  final Profile profile;
  final VoidCallback onClose;
  final VoidCallback onChanged;

  @override
  State<_GaragePanel> createState() => _GaragePanelState();
}

class _GaragePanelState extends State<_GaragePanel> {
  Profile get p => widget.profile;

  void _update(VoidCallback change) {
    setState(change);
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final selected = p.selected;
    return _Backdrop(
      child: Column(
        children: [
          _PanelHeader(
            title: 'المعرض',
            onClose: widget.onClose,
            trailing: _MoneyLabel(p.money),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView(
              children: [
                for (final car in carCatalog) _carCard(car, car.id == selected.id),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _carCard(CarModel car, bool isSelected) {
    final owned = p.owns(car.id);
    final canAfford = p.money >= car.price;

    final Widget action;
    if (isSelected) {
      action = const Chip(label: Text('سيارتك الحالية'));
    } else if (owned) {
      action = OutlinedButton(
        key: ValueKey('select-${car.id}'),
        onPressed: () => _update(() => p.select(car.id)),
        child: const Text('اختر'),
      );
    } else {
      action = FilledButton(
        key: ValueKey('buy-${car.id}'),
        onPressed: canAfford ? () => _update(() => p.buy(car)) : null,
        child: Text(canAfford ? 'اشترِ بـ \$${car.price}' : '\$${car.price}'),
      );
    }

    return Card(
      color: isSelected ? const Color(0xFF1E3A5F) : null,
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 70,
                  height: 120,
                  child: CustomPaint(
                    painter: _CarPreviewPainter(car, Color(p.paintFor(car))),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        car.name,
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                      ),
                      Text(car.description, style: const TextStyle(color: Colors.white70)),
                      const SizedBox(height: 6),
                      _StatBar('السرعة ${car.topSpeedKmh} كم/س', car.maxSpeed / 760),
                      _StatBar('التسارع', car.acceleration / 560),
                      _StatBar('التحكم', car.turnRate / 3.0),
                      const SizedBox(height: 6),
                      action,
                    ],
                  ),
                ),
              ],
            ),
            if (isSelected) ...[
              const SizedBox(height: 8),
              const Text('لون السيارة'),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in [car.color, ...paintColors])
                    GestureDetector(
                      onTap: () => _update(() => p.setPaint(car, c)),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: Color(c),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: p.paintFor(car) == c ? Colors.amber : Colors.white38,
                            width: p.paintFor(car) == c ? 3 : 1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatBar extends StatelessWidget {
  const _StatBar(this.label, this.value);

  final String label;
  final double value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 120,
            child: Text(label, style: const TextStyle(fontSize: 12, color: Colors.white70)),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: value.clamp(0.0, 1.0).toDouble(),
                minHeight: 7,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CarPreviewPainter extends CustomPainter {
  _CarPreviewPainter(this.car, this.color);

  final CarModel car;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / (car.width + 16), size.height / (car.length + 12));
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    paintCar(canvas, car, color);
  }

  @override
  bool shouldRepaint(covariant _CarPreviewPainter old) =>
      old.car != car || old.color != color;
}

class _MissionsPanel extends StatelessWidget {
  const _MissionsPanel({
    required this.offers,
    required this.active,
    required this.onStart,
    required this.onRefresh,
    required this.onCancelActive,
    required this.onClose,
  });

  final List<Mission> offers;
  final Mission? active;
  final ValueChanged<Mission> onStart;
  final VoidCallback onRefresh;
  final VoidCallback onCancelActive;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final current = active;
    return _Backdrop(
      child: Column(
        children: [
          _PanelHeader(
            title: 'المهام',
            onClose: onClose,
            trailing: IconButton(
              onPressed: onRefresh,
              icon: const Icon(Icons.refresh),
              tooltip: 'مهام جديدة',
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView(
              children: [
                if (current != null)
                  Card(
                    color: const Color(0xFF4A3B00),
                    child: ListTile(
                      leading: const Icon(Icons.timer, color: Colors.amber),
                      title: Text('مهمة جارية: ${current.title}'),
                      subtitle: Text(current.progressText),
                      trailing: TextButton(
                        onPressed: onCancelActive,
                        child: const Text('إلغاء'),
                      ),
                    ),
                  ),
                for (final m in offers)
                  Card(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Icon(
                            switch (m.type) {
                              MissionType.delivery => Icons.local_shipping,
                              MissionType.race => Icons.sports_score,
                              MissionType.coins => Icons.monetization_on,
                            },
                            size: 40,
                            color: Colors.amber,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  m.title,
                                  style: const TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  m.description,
                                  style: const TextStyle(color: Colors.white70),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'الجائزة \$${m.reward}  •  الوقت ${m.timeLimit.round()} ثانية',
                                  style: const TextStyle(color: Colors.greenAccent),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            key: ValueKey('start-${m.type.name}'),
                            onPressed: current == null ? () => onStart(m) : null,
                            child: const Text('ابدأ'),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ResultPanel extends StatelessWidget {
  const _ResultPanel({required this.mission, required this.onOk});

  final Mission mission;
  final VoidCallback onOk;

  @override
  Widget build(BuildContext context) {
    final won = mission.state == MissionState.success;
    return _Backdrop(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              won ? Icons.emoji_events : Icons.timer_off,
              size: 80,
              color: won ? Colors.amber : Colors.redAccent,
            ),
            const SizedBox(height: 8),
            Text(
              won ? 'أحسنت! خلّصت المهمة' : 'خلص الوقت!',
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              won ? '+\$${mission.reward}' : 'جرّب مهمة ثانية',
              style: TextStyle(
                fontSize: 24,
                color: won ? Colors.greenAccent : Colors.white70,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onOk,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                child: Text('تمام', style: TextStyle(fontSize: 18)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:math' as math;

import 'cars.dart';

/// An axis-aligned rectangle in world units.
class Box {
  const Box(this.left, this.top, this.right, this.bottom);

  final double left;
  final double top;
  final double right;
  final double bottom;

  double get width => right - left;
  double get height => bottom - top;
}

class Tree {
  const Tree(this.x, this.y, this.radius, this.height);

  final double x;
  final double y;
  final double radius;
  final double height;
}

class Building {
  const Building(this.box, this.colorIndex, this.height);

  final Box box;
  final int colorIndex;

  /// How tall the building is, in world units (used for the 3D look).
  final double height;
}

enum BlockKind { city, park, lake }

/// One city block: the square between four roads.
class Block {
  const Block({
    required this.bx,
    required this.by,
    required this.kind,
    required this.interior,
    required this.buildings,
    required this.trees,
    required this.water,
    required this.coinX,
    required this.coinY,
  });

  final int bx;
  final int by;
  final BlockKind kind;

  /// The area inside the roads (sidewalk included).
  final Box interior;
  final List<Building> buildings;
  final List<Tree> trees;
  final Box? water;

  /// Where this block's coin sits on the road, if it has one.
  final double? coinX;
  final double? coinY;

  bool get hasCoin => coinX != null;
}

class Car {
  double x = 0;
  double y = 0;

  /// Radians, 0 = facing up (towards negative y), clockwise positive.
  double heading = 0;

  /// World units per second; negative when reversing.
  double speed = 0;
}

enum Dir { north, east, south, west }

/// A computer-driven car that follows the roads and turns at junctions.
/// Drives on the right-hand side of the road.
class TrafficCar {
  TrafficCar({
    required this.dir,
    required this.line,
    required this.along,
    required this.cruise,
    required this.model,
    required this.color,
  });

  static const double laneOffset = 36;

  Dir dir;

  /// Index of the road it is on: x = line * blockSize for north/south
  /// roads, y = line * blockSize for east/west roads.
  int line;

  /// Position along that road.
  double along;

  final double cruise;
  final CarModel model;
  final int color;

  double speed = 0;
  double stopTimer = 0;
  double blockedTime = 0;

  bool get vertical => dir == Dir.north || dir == Dir.south;
  int get sign => (dir == Dir.south || dir == Dir.east) ? 1 : -1;

  double get x => vertical
      ? line * OpenWorld.blockSize + (dir == Dir.north ? laneOffset : -laneOffset)
      : along;

  double get y => vertical
      ? along
      : line * OpenWorld.blockSize + (dir == Dir.east ? laneOffset : -laneOffset);

  double get heading => switch (dir) {
        Dir.north => 0.0,
        Dir.east => math.pi / 2,
        Dir.south => math.pi,
        Dir.west => -math.pi / 2,
      };

  double get forwardX => math.sin(heading);
  double get forwardY => -math.cos(heading);
}

/// An endless, procedurally generated city to drive around in.
///
/// Roads run along every multiple of [blockSize] in both directions, so the
/// map is a grid. What is inside each block (buildings, a park or a lake) is
/// generated from the block's coordinates and [seed], so it is always the
/// same when you drive back to it. Pure Dart, no Flutter, so it is easy to
/// test.
class OpenWorld {
  OpenWorld({this.seed = 1, this.trafficCount = 14, CarModel? model})
      : model = model ?? carCatalog.first,
        _rnd = math.Random(seed + 1);

  static const double blockSize = 520;
  static const double roadWidth = 150;
  static const double sidewalk = 14;

  static const double carRadius = 24;
  static const double trafficRadius = 22;
  static const double maxReverseSpeed = 180;
  static const double braking = 720;
  static const double friction = 180;
  static const double coinRadius = 16;

  final int seed;
  final int trafficCount;
  final math.Random _rnd;

  /// The car being driven; sets speed, acceleration and handling.
  CarModel model;

  final Car car = Car();
  final List<TrafficCar> traffic = [];

  /// Coins collected so far.
  int coins = 0;

  /// Seconds since the world started.
  double time = 0;

  /// [time] of the last crash into something, or a large negative number.
  double lastCrashAt = -1000;

  final Set<(int, int)> _collected = {};
  final Map<(int, int), Block> _cache = {};

  static int cellOf(double v) => (v / blockSize).floor();

  double get maxRoadSpeed => model.maxSpeed;
  double get maxOffRoadSpeed =>
      model.maxSpeed * (model.style == CarStyle.suv ? 0.7 : 0.4);

  bool isCollected(int bx, int by) => _collected.contains((bx, by));

  bool isOnRoad(double x, double y) {
    final dx = (x - (x / blockSize).round() * blockSize).abs();
    final dy = (y - (y / blockSize).round() * blockSize).abs();
    return dx < roadWidth / 2 || dy < roadWidth / 2;
  }

  Block blockAt(int bx, int by) {
    final key = (bx, by);
    final cached = _cache[key];
    if (cached != null) return cached;
    if (_cache.length > 600) _cache.clear();
    return _cache[key] = _generate(bx, by);
  }

  /// The nearest coin not yet collected, within a few blocks.
  (double, double)? nearestCoin() {
    final cx = cellOf(car.x);
    final cy = cellOf(car.y);
    (double, double)? best;
    var bestD = double.infinity;
    for (var by = cy - 3; by <= cy + 3; by++) {
      for (var bx = cx - 3; bx <= cx + 3; bx++) {
        final b = blockAt(bx, by);
        if (!b.hasCoin || isCollected(bx, by)) continue;
        final dx = b.coinX! - car.x;
        final dy = b.coinY! - car.y;
        final d = dx * dx + dy * dy;
        if (d < bestD) {
          bestD = d;
          best = (b.coinX!, b.coinY!);
        }
      }
    }
    return best;
  }

  /// Advances the world by [dt] seconds.
  ///
  /// [throttle] is 1 for gas, -1 for brake/reverse, 0 for neither.
  /// [steer] is -1 for left, 1 for right, 0 for straight.
  void update(double dt, {required double throttle, required double steer}) {
    dt = math.min(math.max(dt, 0.0), 0.05);
    time += dt;

    final accel = model.acceleration;
    if (throttle > 0) {
      car.speed += (car.speed < 0 ? braking : accel) * throttle * dt;
    } else if (throttle < 0) {
      car.speed += (car.speed > 0 ? braking : accel * 0.6) * throttle * dt;
    } else if (car.speed > 0) {
      car.speed = math.max(0.0, car.speed - friction * dt);
    } else {
      car.speed = math.min(0.0, car.speed + friction * dt);
    }

    final limit = isOnRoad(car.x, car.y) ? maxRoadSpeed : maxOffRoadSpeed;
    if (car.speed > limit) {
      car.speed = math.max(limit, car.speed - braking * dt);
    }
    if (car.speed < -maxReverseSpeed) car.speed = -maxReverseSpeed;

    // Steering only works while moving, and flips when reversing.
    final grip = math.min(1.0, car.speed.abs() / 120);
    final direction = car.speed >= 0 ? 1.0 : -1.0;
    car.heading += steer * model.turnRate * grip * direction * dt;

    car.x += math.sin(car.heading) * car.speed * dt;
    car.y -= math.cos(car.heading) * car.speed * dt;

    _updateTraffic(dt);
    _resolveCollisions();
    _collectCoins();
  }

  // ---------------------------------------------------------------- traffic

  static final List<CarModel> _trafficModels = carCatalog
      .where((c) => c.style != CarStyle.sports)
      .toList(growable: false);

  static const List<int> _trafficPaints = [
    0xFFECEFF1,
    0xFF90A4AE,
    0xFF37474F,
    0xFF8D6E63,
    0xFF5C6BC0,
    0xFF26A69A,
    0xFFD84315,
    0xFF7CB342,
  ];

  void _updateTraffic(double dt) {
    traffic.removeWhere((t) => _dist2(t.x, t.y, car.x, car.y) > 1800 * 1800);
    var attempts = 0;
    while (traffic.length < trafficCount && attempts < 4) {
      attempts++;
      _spawnTraffic();
    }

    for (final t in traffic) {
      var target = t.cruise;
      if (t.stopTimer > 0) {
        t.stopTimer -= dt;
        target = 0;
      } else if (_trafficBlocked(t)) {
        t.blockedTime += dt;
        target = 0;
      } else {
        t.blockedTime = 0;
      }
      t.speed += (target - t.speed) * math.min(1.0, dt * 3);

      final next = t.sign > 0
          ? ((t.along / blockSize).floor() + 1) * blockSize
          : ((t.along / blockSize).ceil() - 1) * blockSize;
      t.along += t.sign * t.speed * dt;
      final crossed = t.sign > 0 ? t.along >= next : t.along <= next;
      if (crossed) {
        final roll = _rnd.nextDouble();
        if (roll < 0.35) {
          final turn = roll < 0.175 ? 1 : 3; // right or left
          final newLine = (next / blockSize).round();
          t.along = t.line * blockSize;
          t.line = newLine;
          t.dir = Dir.values[(t.dir.index + turn) % 4];
        }
      }
    }
  }

  bool _isAhead(TrafficCar t, double ox, double oy, double range) {
    final dx = ox - t.x;
    final dy = oy - t.y;
    final ahead = dx * t.forwardX + dy * t.forwardY;
    final side = (dx * t.forwardY - dy * t.forwardX).abs();
    return ahead > 0 && ahead < range && side < 30;
  }

  bool _trafficBlocked(TrafficCar t) {
    if (_isAhead(t, car.x, car.y, 110)) return true;
    // Give up waiting on other traffic after a while, so jams clear.
    if (t.blockedTime > 3) return false;
    for (final o in traffic) {
      if (!identical(o, t) && _isAhead(t, o.x, o.y, 90)) return true;
    }
    return false;
  }

  void _spawnTraffic() {
    final angle = _rnd.nextDouble() * 2 * math.pi;
    final dist = 900 + _rnd.nextDouble() * 600;
    final px = car.x + math.cos(angle) * dist;
    final py = car.y + math.sin(angle) * dist;

    final Dir dir;
    final int line;
    final double along;
    if (_rnd.nextBool()) {
      line = (px / blockSize).round();
      along = py;
      dir = _rnd.nextBool() ? Dir.north : Dir.south;
    } else {
      line = (py / blockSize).round();
      along = px;
      dir = _rnd.nextBool() ? Dir.east : Dir.west;
    }

    final t = TrafficCar(
      dir: dir,
      line: line,
      along: along,
      cruise: 140 + _rnd.nextDouble() * 100,
      model: _trafficModels[_rnd.nextInt(_trafficModels.length)],
      color: _trafficPaints[_rnd.nextInt(_trafficPaints.length)],
    );
    for (final o in traffic) {
      if (_dist2(o.x, o.y, t.x, t.y) < 150 * 150) return;
    }
    t.speed = t.cruise;
    traffic.add(t);
  }

  static double _dist2(double ax, double ay, double bx, double by) {
    final dx = ax - bx;
    final dy = ay - by;
    return dx * dx + dy * dy;
  }

  // ------------------------------------------------------------- collisions

  Iterable<Block> _nearbyBlocks() sync* {
    final cx = cellOf(car.x);
    final cy = cellOf(car.y);
    for (var dy = -1; dy <= 1; dy++) {
      for (var dx = -1; dx <= 1; dx++) {
        yield blockAt(cx + dx, cy + dy);
      }
    }
  }

  void _resolveCollisions() {
    var hit = false;
    for (final block in _nearbyBlocks()) {
      for (final building in block.buildings) {
        if (_pushOutOfBox(building.box)) hit = true;
      }
      for (final tree in block.trees) {
        if (_pushOutOfCircle(tree.x, tree.y, tree.radius * 0.6)) hit = true;
      }
      final water = block.water;
      if (water != null && _pushOutOfBox(water)) hit = true;
    }
    for (final t in traffic) {
      if (_pushOutOfCircle(t.x, t.y, trafficRadius)) {
        hit = true;
        t.stopTimer = 1.5;
      }
    }
    if (hit) {
      if (car.speed.abs() > 60) lastCrashAt = time;
      car.speed = car.speed.abs() > 60 ? -car.speed * 0.3 : 0;
    }
  }

  bool _pushOutOfBox(Box b) {
    final px = math.min(math.max(car.x, b.left), b.right);
    final py = math.min(math.max(car.y, b.top), b.bottom);
    final dx = car.x - px;
    final dy = car.y - py;
    final d2 = dx * dx + dy * dy;
    if (d2 >= carRadius * carRadius) return false;
    if (d2 == 0) {
      // Centre is inside the box: leave by the nearest edge.
      final toLeft = car.x - b.left;
      final toRight = b.right - car.x;
      final toTop = car.y - b.top;
      final toBottom = b.bottom - car.y;
      final m = math.min(math.min(toLeft, toRight), math.min(toTop, toBottom));
      if (m == toLeft) {
        car.x = b.left - carRadius;
      } else if (m == toRight) {
        car.x = b.right + carRadius;
      } else if (m == toTop) {
        car.y = b.top - carRadius;
      } else {
        car.y = b.bottom + carRadius;
      }
      return true;
    }
    final d = math.sqrt(d2);
    car.x += dx / d * (carRadius - d);
    car.y += dy / d * (carRadius - d);
    return true;
  }

  bool _pushOutOfCircle(double x, double y, double radius) {
    final dx = car.x - x;
    final dy = car.y - y;
    final minDist = carRadius + radius;
    final d2 = dx * dx + dy * dy;
    if (d2 >= minDist * minDist) return false;
    final d = math.sqrt(d2);
    if (d == 0) {
      car.y = y + minDist;
    } else {
      car.x = x + dx / d * minDist;
      car.y = y + dy / d * minDist;
    }
    return true;
  }

  void _collectCoins() {
    for (final block in _nearbyBlocks()) {
      if (!block.hasCoin || isCollected(block.bx, block.by)) continue;
      final dx = car.x - block.coinX!;
      final dy = car.y - block.coinY!;
      const reach = carRadius + coinRadius;
      if (dx * dx + dy * dy < reach * reach) {
        _collected.add((block.bx, block.by));
        coins++;
      }
    }
  }

  // ------------------------------------------------------------- generation

  int _hash(int bx, int by) {
    var h = seed * 374761393 + bx * 668265263 + by * 1274126177;
    h = (h ^ (h >> 13)) * 1103515245;
    return (h ^ (h >> 16)) & 0x3fffffff;
  }

  Block _generate(int bx, int by) {
    final rnd = math.Random(_hash(bx, by));
    const half = roadWidth / 2;
    final interior = Box(
      bx * blockSize + half,
      by * blockSize + half,
      (bx + 1) * blockSize - half,
      (by + 1) * blockSize - half,
    );
    final inner = Box(
      interior.left + sidewalk,
      interior.top + sidewalk,
      interior.right - sidewalk,
      interior.bottom - sidewalk,
    );

    final roll = rnd.nextDouble();
    final kind = roll < 0.6
        ? BlockKind.city
        : roll < 0.9
            ? BlockKind.park
            : BlockKind.lake;

    final buildings = <Building>[];
    final trees = <Tree>[];
    Box? water;

    switch (kind) {
      case BlockKind.city:
        if (rnd.nextDouble() < 0.2) {
          buildings.add(Building(
            _inset(inner, 6),
            rnd.nextInt(6),
            160 + rnd.nextDouble() * 120,
          ));
        } else {
          const gap = 30.0;
          final slotW = (inner.width - gap) / 2;
          final slotH = (inner.height - gap) / 2;
          for (var row = 0; row < 2; row++) {
            for (var col = 0; col < 2; col++) {
              if (rnd.nextDouble() > 0.85) continue;
              final left = inner.left + col * (slotW + gap);
              final top = inner.top + row * (slotH + gap);
              final slot = Box(left, top, left + slotW, top + slotH);
              buildings.add(Building(
                _inset(slot, 4 + rnd.nextDouble() * 14),
                rnd.nextInt(6),
                50 + rnd.nextDouble() * 170,
              ));
            }
          }
        }
      case BlockKind.park:
        final count = 6 + rnd.nextInt(8);
        for (var i = 0; i < count; i++) {
          final r = 14 + rnd.nextDouble() * 14;
          trees.add(Tree(
            inner.left + r + rnd.nextDouble() * (inner.width - 2 * r),
            inner.top + r + rnd.nextDouble() * (inner.height - 2 * r),
            r,
            40 + rnd.nextDouble() * 40,
          ));
        }
      case BlockKind.lake:
        water = _inset(inner, 24);
    }

    double? coinX;
    double? coinY;
    if (rnd.nextDouble() < 0.7) {
      if (rnd.nextBool()) {
        coinX = bx * blockSize + blockSize / 2;
        coinY = by * blockSize;
      } else {
        coinX = bx * blockSize;
        coinY = by * blockSize + blockSize / 2;
      }
    }

    return Block(
      bx: bx,
      by: by,
      kind: kind,
      interior: interior,
      buildings: buildings,
      trees: trees,
      water: water,
      coinX: coinX,
      coinY: coinY,
    );
  }

  static Box _inset(Box b, double by) =>
      Box(b.left + by, b.top + by, b.right - by, b.bottom - by);
}

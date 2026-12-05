import 'dart:math' as math;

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
  const Tree(this.x, this.y, this.radius);

  final double x;
  final double y;
  final double radius;
}

class Building {
  const Building(this.box, this.colorIndex);

  final Box box;
  final int colorIndex;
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

/// An endless, procedurally generated city to drive around in.
///
/// Roads run along every multiple of [blockSize] in both directions, so the
/// map is a grid. What is inside each block (buildings, a park or a lake) is
/// generated from the block's coordinates and [seed], so it is always the
/// same when you drive back to it. Pure Dart, no Flutter, so it is easy to
/// test.
class OpenWorld {
  OpenWorld({this.seed = 1});

  static const double blockSize = 520;
  static const double roadWidth = 150;
  static const double sidewalk = 14;

  static const double carLength = 52;
  static const double carWidth = 28;
  static const double carRadius = 24;

  static const double maxRoadSpeed = 520;
  static const double maxOffRoadSpeed = 200;
  static const double maxReverseSpeed = 180;
  static const double acceleration = 360;
  static const double braking = 720;
  static const double friction = 180;
  static const double turnRate = 2.6;

  static const double coinRadius = 16;

  final int seed;
  final Car car = Car();

  /// Coins collected so far.
  int coins = 0;

  /// Seconds of driving so far.
  double time = 0;

  /// [time] of the last crash into something, or a large negative number.
  double lastCrashAt = -1000;

  final Set<(int, int)> _collected = {};
  final Map<(int, int), Block> _cache = {};

  static int cellOf(double v) => (v / blockSize).floor();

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

  /// Advances the world by [dt] seconds.
  ///
  /// [throttle] is 1 for gas, -1 for brake/reverse, 0 for neither.
  /// [steer] is -1 for left, 1 for right, 0 for straight.
  void update(double dt, {required double throttle, required double steer}) {
    dt = math.min(math.max(dt, 0.0), 0.05);
    time += dt;

    if (throttle > 0) {
      car.speed += (car.speed < 0 ? braking : acceleration) * throttle * dt;
    } else if (throttle < 0) {
      car.speed +=
          (car.speed > 0 ? braking : acceleration * 0.6) * throttle * dt;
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
    car.heading += steer * turnRate * grip * direction * dt;

    car.x += math.sin(car.heading) * car.speed * dt;
    car.y -= math.cos(car.heading) * car.speed * dt;

    _resolveCollisions();
    _collectCoins();
  }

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
        if (_pushOutOfCircle(tree.x, tree.y, tree.radius)) hit = true;
      }
      final water = block.water;
      if (water != null && _pushOutOfBox(water)) hit = true;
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
      final reach = carRadius + coinRadius;
      if (dx * dx + dy * dy < reach * reach) {
        _collected.add((block.bx, block.by));
        coins++;
      }
    }
  }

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
          buildings.add(Building(_inset(inner, 6), rnd.nextInt(6)));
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
              buildings.add(
                Building(_inset(slot, 4 + rnd.nextDouble() * 14), rnd.nextInt(6)),
              );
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

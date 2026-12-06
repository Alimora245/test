import 'dart:math' as math;

import 'world.dart';

enum MissionType { delivery, race, coins }

enum MissionState { active, success, failed }

class Mission {
  Mission({
    required this.type,
    required this.title,
    required this.description,
    required this.reward,
    required this.timeLimit,
    this.targets = const [],
    this.coinGoal = 0,
  }) : timeLeft = timeLimit;

  /// How close the car must get to a target to reach it.
  static const double reach = 75;

  final MissionType type;
  final String title;
  final String description;
  final int reward;
  final double timeLimit;

  /// Points to drive to, in order (delivery and race).
  final List<(double, double)> targets;

  /// Coins to collect (coin rush).
  final int coinGoal;

  double timeLeft;
  int targetIndex = 0;
  int coinsCollected = 0;
  int _coinsAtStart = 0;
  MissionState state = MissionState.active;

  void begin(OpenWorld world) {
    timeLeft = timeLimit;
    targetIndex = 0;
    coinsCollected = 0;
    _coinsAtStart = world.coins;
    state = MissionState.active;
  }

  /// Where the player should drive next, if anywhere.
  (double, double)? target(OpenWorld world) {
    if (type == MissionType.coins) return world.nearestCoin();
    return targetIndex < targets.length ? targets[targetIndex] : null;
  }

  String get progressText => switch (type) {
        MissionType.delivery =>
          targetIndex == 0 ? 'روح استلم الطلب 📦' : 'وصّل الطلب للزبون 🏁',
        MissionType.race => 'نقطة ${targetIndex + 1} من ${targets.length}',
        MissionType.coins => 'العملات $coinsCollected / $coinGoal',
      };

  void update(OpenWorld world, double dt) {
    if (state != MissionState.active) return;
    timeLeft -= dt;

    if (type == MissionType.coins) {
      coinsCollected = world.coins - _coinsAtStart;
      if (coinsCollected >= coinGoal) state = MissionState.success;
    } else {
      final (tx, ty) = targets[targetIndex];
      final dx = world.car.x - tx;
      final dy = world.car.y - ty;
      if (dx * dx + dy * dy < reach * reach) {
        targetIndex++;
        if (targetIndex >= targets.length) state = MissionState.success;
      }
    }

    if (state == MissionState.active && timeLeft <= 0) {
      timeLeft = 0;
      state = MissionState.failed;
    }
  }
}

/// Makes three new missions around the point ([px], [py]): one delivery,
/// one checkpoint race and one coin rush. Targets are always on junctions,
/// so they can be reached by road.
List<Mission> generateMissions(math.Random rnd, double px, double py) {
  const b = OpenWorld.blockSize;
  final ci = (px / b).round();
  final cj = (py / b).round();

  (int, int) hop(int fromI, int fromJ, int minD, int maxD) {
    while (true) {
      final di = rnd.nextInt(2 * maxD + 1) - maxD;
      final dj = rnd.nextInt(2 * maxD + 1) - maxD;
      final d = di.abs() + dj.abs();
      if (d >= minD && d <= maxD) return (fromI + di, fromJ + dj);
    }
  }

  int blocksBetween((int, int) a, (int, int) c) =>
      (a.$1 - c.$1).abs() + (a.$2 - c.$2).abs();

  (double, double) point((int, int) p) => (p.$1 * b, p.$2 * b);

  int roundTo50(double v) => (v / 50).round() * 50;

  // Delivery.
  final start = (ci, cj);
  final pickup = hop(ci, cj, 2, 3);
  final dropoff = hop(pickup.$1, pickup.$2, 4, 6);
  final deliveryBlocks = blocksBetween(start, pickup) + blocksBetween(pickup, dropoff);
  final delivery = Mission(
    type: MissionType.delivery,
    title: 'توصيل طلب',
    description: 'استلم الطلب من النقطة الخضراء ووصّله للزبون قبل ما يخلص الوقت',
    reward: roundTo50(250 + deliveryBlocks * 70),
    timeLimit: (deliveryBlocks * b / 210 + 20).roundToDouble(),
    targets: [point(pickup), point(dropoff)],
  );

  // Race through checkpoints.
  final checkpoints = <(int, int)>[];
  var at = start;
  var raceBlocks = 0;
  for (var i = 0; i < 5; i++) {
    final next = hop(at.$1, at.$2, 1, 2);
    raceBlocks += blocksBetween(at, next);
    checkpoints.add(next);
    at = next;
  }
  final race = Mission(
    type: MissionType.race,
    title: 'سباق النقاط',
    description: 'مر على ٥ نقاط بالترتيب بأسرع وقت',
    reward: roundTo50(400 + raceBlocks * 80),
    timeLimit: (raceBlocks * b / 260 + 12).roundToDouble(),
    targets: [for (final c in checkpoints) point(c)],
  );

  // Coin rush.
  final goal = 5 + rnd.nextInt(4);
  final coins = Mission(
    type: MissionType.coins,
    title: 'جمع العملات',
    description: 'اجمع $goal عملات ذهبية قبل ما يخلص الوقت',
    reward: goal * 120,
    timeLimit: 45.0 + goal * 8,
    coinGoal: goal,
  );

  return [delivery, race, coins];
}

import 'dart:math' as math;

import 'package:car_game/missions.dart';
import 'package:car_game/world.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late OpenWorld world;
  late List<Mission> missions;

  setUp(() {
    world = OpenWorld(seed: 3, trafficCount: 0);
    missions = generateMissions(math.Random(9), 0, 0);
  });

  Mission ofType(MissionType type) => missions.firstWhere((m) => m.type == type);

  test('makes one mission of each type with rewards and time', () {
    expect(missions.map((m) => m.type).toSet(), MissionType.values.toSet());
    for (final m in missions) {
      expect(m.reward, greaterThan(0));
      expect(m.timeLimit, greaterThan(0));
    }
    expect(ofType(MissionType.delivery).targets, hasLength(2));
    expect(ofType(MissionType.race).targets, hasLength(5));
  });

  test('targets are on roads', () {
    for (final m in missions) {
      for (final (x, y) in m.targets) {
        expect(world.isOnRoad(x, y), isTrue);
      }
    }
  });

  test('delivery succeeds after visiting pickup then drop-off', () {
    final m = ofType(MissionType.delivery)..begin(world);
    for (final (x, y) in m.targets) {
      expect(m.state, MissionState.active);
      world.car
        ..x = x
        ..y = y;
      m.update(world, 0.1);
    }
    expect(m.state, MissionState.success);
  });

  test('race fails when time runs out', () {
    final m = ofType(MissionType.race)..begin(world);
    m.update(world, m.timeLimit + 1);
    expect(m.state, MissionState.failed);
    expect(m.timeLeft, 0);
  });

  test('coin rush counts only coins picked up during the mission', () {
    world.coins = 3;
    final m = ofType(MissionType.coins)..begin(world);
    world.coins = 3 + m.coinGoal - 1;
    m.update(world, 0.1);
    expect(m.state, MissionState.active);
    expect(m.coinsCollected, m.coinGoal - 1);
    world.coins++;
    m.update(world, 0.1);
    expect(m.state, MissionState.success);
  });
}

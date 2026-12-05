import 'dart:math' as math;

import 'package:car_game/world.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  void drive(OpenWorld w, double seconds,
      {double throttle = 0, double steer = 0}) {
    for (var t = 0.0; t < seconds; t += 0.02) {
      w.update(0.02, throttle: throttle, steer: steer);
    }
  }

  test('the car starts on a road', () {
    final w = OpenWorld(seed: 3);
    expect(w.isOnRoad(w.car.x, w.car.y), isTrue);
    expect(w.isOnRoad(OpenWorld.blockSize / 2, OpenWorld.blockSize / 2), isFalse);
  });

  test('the same seed gives the same city', () {
    final a = OpenWorld(seed: 42);
    final b = OpenWorld(seed: 42);
    for (var i = -3; i <= 3; i++) {
      final ba = a.blockAt(i, i * 2);
      final bb = b.blockAt(i, i * 2);
      expect(ba.kind, bb.kind);
      expect(ba.buildings.length, bb.buildings.length);
      expect(ba.trees.length, bb.trees.length);
      expect(ba.coinX, bb.coinX);
    }
  });

  test('gas drives forward (up), friction stops the car', () {
    final w = OpenWorld(seed: 1);
    drive(w, 1, throttle: 1);
    expect(w.car.speed, greaterThan(300));
    expect(w.car.y, lessThan(-100));
    expect(w.car.x.abs(), lessThan(0.001));
    drive(w, 4);
    expect(w.car.speed, 0);
  });

  test('brake then reverse', () {
    final w = OpenWorld(seed: 1);
    drive(w, 2, throttle: -1);
    expect(w.car.speed, -OpenWorld.maxReverseSpeed);
    expect(w.car.y, greaterThan(0));
  });

  test('steering only turns a moving car', () {
    final w = OpenWorld(seed: 1);
    drive(w, 0.5, steer: 1);
    expect(w.car.heading, 0);
    drive(w, 0.5, throttle: 1, steer: 1);
    expect(w.car.heading, greaterThan(0));
  });

  test('cannot drive through a building', () {
    final w = OpenWorld(seed: 7);
    Building? target;
    for (var bx = -5; bx <= 5 && target == null; bx++) {
      for (var by = -5; by <= 5 && target == null; by++) {
        final block = w.blockAt(bx, by);
        if (block.buildings.isEmpty) continue;
        // The building closest to the block's top edge has open space above.
        final top = block.buildings.map((b) => b.box.top).reduce(math.min);
        target = block.buildings.firstWhere((b) => b.box.top == top);
      }
    }
    expect(target, isNotNull);
    final box = target!.box;

    w.car
      ..x = (box.left + box.right) / 2
      ..y = box.top - 60
      ..heading = math.pi; // facing down, towards the building
    drive(w, 3, throttle: 1);

    expect(w.car.y + OpenWorld.carRadius, lessThanOrEqualTo(box.top + 0.5));
  });

  test('driving over a coin collects it once', () {
    final w = OpenWorld(seed: 11);
    Block? withCoin;
    for (var bx = 0; bx < 10 && withCoin == null; bx++) {
      final block = w.blockAt(bx, 0);
      if (block.hasCoin) withCoin = block;
    }
    expect(withCoin, isNotNull);

    w.car
      ..x = withCoin!.coinX!
      ..y = withCoin.coinY!;
    w.update(0.01, throttle: 0, steer: 0);
    expect(w.coins, 1);
    expect(w.isCollected(withCoin.bx, withCoin.by), isTrue);

    w.update(0.01, throttle: 0, steer: 0);
    expect(w.coins, 1);
  });

  test('off road is slower than on road', () {
    final w = OpenWorld(seed: 1);
    // Drive along the grass on a lake's shore, away from any road.
    final block = List.generate(300, (i) => w.blockAt(i, 3))
        .firstWhere((b) => b.kind == BlockKind.lake);
    final water = block.water!;
    w.car
      ..x = block.interior.left + 20
      ..y = water.top - 1 - OpenWorld.carRadius
      ..heading = math.pi / 2; // facing right, along the lake's top shore
    drive(w, 0.6, throttle: 1);
    expect(w.isOnRoad(w.car.x, w.car.y), isFalse);
    expect(w.car.speed, lessThanOrEqualTo(OpenWorld.maxOffRoadSpeed + 1));
  });
}

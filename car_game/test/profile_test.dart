import 'package:car_game/cars.dart';
import 'package:car_game/profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('starts with money and the first car only', () async {
    SharedPreferences.setMockInitialValues({});
    final p = await Profile.load();
    expect(p.money, Profile.startingMoney);
    expect(p.selected.id, carCatalog.first.id);
    expect(p.owns('hatch'), isTrue);
    expect(p.owns('muscle'), isFalse);
  });

  test('cannot buy a car without enough money', () async {
    SharedPreferences.setMockInitialValues({'money': 100});
    final p = await Profile.load();
    expect(p.buy(carById('sedan')), isFalse);
    expect(p.money, 100);
    expect(p.owns('sedan'), isFalse);
  });

  test('buying a car pays for it, keeps it and selects it', () async {
    SharedPreferences.setMockInitialValues({'money': 7000});
    final p = await Profile.load();
    expect(p.buy(carById('muscle')), isTrue);
    expect(p.money, 1000);
    expect(p.owns('muscle'), isTrue);
    expect(p.selected.id, 'muscle');
    expect(p.buy(carById('muscle')), isFalse);

    p.select('hatch');
    expect(p.selected.id, 'hatch');
    p.select('sports'); // not owned: ignored
    expect(p.selected.id, 'hatch');
  });

  test('remembers paint per car', () async {
    SharedPreferences.setMockInitialValues({});
    final p = await Profile.load();
    final sedan = carById('sedan');
    expect(p.paintFor(sedan), sedan.color);
    p.setPaint(sedan, 0xFF000000);
    expect(p.paintFor(sedan), 0xFF000000);
  });
}

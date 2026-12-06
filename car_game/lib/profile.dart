import 'package:shared_preferences/shared_preferences.dart';

import 'cars.dart';

/// The player's saved progress: money, cars owned, chosen car and paint.
class Profile {
  Profile._(this._prefs);

  static Future<Profile> load() async =>
      Profile._(await SharedPreferences.getInstance());

  static const int startingMoney = 500;

  /// Money earned for each coin picked up.
  static const int coinValue = 25;

  final SharedPreferences _prefs;

  int get money => _prefs.getInt('money') ?? startingMoney;
  set money(int value) {
    _prefs.setInt('money', value);
  }

  int get missionsDone => _prefs.getInt('missions_done') ?? 0;

  void addMissionDone() {
    _prefs.setInt('missions_done', missionsDone + 1);
  }

  Set<String> get _owned =>
      {...?_prefs.getStringList('owned'), carCatalog.first.id};

  bool owns(String id) => _owned.contains(id);

  CarModel get selected => carById(_prefs.getString('selected') ?? '');

  void select(String id) {
    if (owns(id)) _prefs.setString('selected', id);
  }

  /// Buys [car] and selects it. Returns false if already owned or too
  /// expensive.
  bool buy(CarModel car) {
    if (owns(car.id) || money < car.price) return false;
    money -= car.price;
    _prefs.setStringList('owned', [..._owned, car.id]);
    select(car.id);
    return true;
  }

  /// Paint chosen for a car: an ARGB colour, or the car's own colour.
  int paintFor(CarModel car) => _prefs.getInt('paint_${car.id}') ?? car.color;

  void setPaint(CarModel car, int color) {
    _prefs.setInt('paint_${car.id}', color);
  }
}

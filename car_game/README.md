# عالم السيارات (Car World)

An open-world driving game built with Flutter. Drive around an endless city, earn money, do missions and buy new cars.

## What's in it

- **Open world:** an endless city of roads, junctions, buildings, parks and lakes, generated as you drive. Places stay the same when you come back.
- **3D-style camera:** the default view follows behind the car and turns with it, and buildings and trees have height. A button switches to a flat map view from above.
- **Traffic:** computer-driven cars follow the roads, turn at junctions and stop when you're in front of them.
- **Money:** each gold coin is worth $25, and missions pay more. Money and cars are saved on the phone.
- **Showroom:** 5 cars with different speed, acceleration and handling (hatchback, family sedan, desert SUV, V8 muscle car, supercar), and paint colours to choose from.
- **Missions:** delivery (pick up, then drop off), a checkpoint race and a coin rush, each against the clock. The arrow around the car and the minimap point to the next target.
- **Controls:** ← → to steer, ↑ for gas, ↓ to brake and reverse. On a keyboard: the arrow keys or WASD.

## Files

- `lib/cars.dart`: the cars and their stats and prices
- `lib/world.dart`: the city generator, car physics, traffic, collisions and coins (plain Dart)
- `lib/missions.dart`: mission types and how they are generated
- `lib/profile.dart`: saved money, cars and paint
- `lib/world_painter.dart`: draws the city, the 3D buildings and the minimap
- `lib/car_art.dart`: draws each car model
- `lib/main.dart`: the screen, HUD, controls and menus
- `test/`: tests for the world, missions, saved profile and screens

## Run it

```bash
cd car_game
flutter create . --platforms android --project-name car_game
flutter run
```

GitHub Actions builds an APK on every push to `main` that changes this folder (workflow `Build Car Game APK`).

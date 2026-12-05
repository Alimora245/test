# عالم السيارات (Car World)

An open-world driving game built with Flutter. Drive freely around an endless city of roads, buildings, parks and lakes, and collect gold coins.

- **Controls:** ← → to steer, ↑ for gas, ↓ to brake and reverse. On a keyboard: the arrow keys or WASD.
- The city is generated as you drive and stays the same when you come back to a spot.
- You go faster on roads than on grass or sidewalks. Buildings, trees and water block the car.

## Files

- `lib/world.dart`: the city generator, car physics, collisions and coins (plain Dart)
- `lib/world_painter.dart`: draws the city and the car
- `lib/main.dart`: the screen, on-screen controls and HUD
- `test/`: tests for the world logic and the screen

## Run it

```bash
cd car_game
flutter create . --platforms android --project-name car_game
flutter run
```

GitHub Actions builds an APK on every push to `main` that changes this folder (workflow `Build Car Game APK`).

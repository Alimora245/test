import 'package:flutter/material.dart';

import 'cars.dart';

/// Draws [model] centred on the origin, facing up (towards negative y),
/// in world units. Used for the player, traffic and the showroom preview.
void paintCar(Canvas canvas, CarModel model, Color color, {bool braking = false}) {
  final l = model.length;
  final w = model.width;
  final style = model.style;

  final radius = switch (style) {
    CarStyle.hatchback => 10.0,
    CarStyle.sedan => 9.0,
    CarStyle.suv => 6.0,
    CarStyle.muscle => 7.0,
    CarStyle.sports => 12.0,
  };

  RRect rr(double left, double top, double width, double height, double r) =>
      RRect.fromRectAndRadius(
        Rect.fromLTWH(left, top, width, height),
        Radius.circular(r),
      );

  // Shadow.
  canvas.drawRRect(
    rr(-w / 2 + 4, -l / 2 + 5, w, l, radius),
    Paint()..color = Colors.black38,
  );

  // Wheels.
  final wheel = Paint()..color = const Color(0xFF151515);
  final wheelW = style == CarStyle.suv ? 9.0 : 7.0;
  for (final dy in [-l * 0.3, l * 0.3]) {
    for (final dx in [-w / 2, w / 2]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(dx, dy), width: wheelW, height: l * 0.22),
          const Radius.circular(2),
        ),
        wheel,
      );
    }
  }

  // Sports car spoiler sticks out past the body.
  if (style == CarStyle.sports) {
    canvas.drawRRect(
      rr(-w / 2 - 2, l / 2 - 6, w + 4, 6, 2),
      Paint()..color = const Color(0xFF212121),
    );
  }

  // Body.
  canvas.drawRRect(rr(-w / 2, -l / 2, w, l, radius), Paint()..color = color);
  // Side highlight.
  canvas.drawRRect(
    rr(-w / 2 + 2, -l / 2 + 3, w * 0.18, l - 6, radius / 2),
    Paint()..color = Colors.white.withValues(alpha: 0.18),
  );

  // Racing stripes over the whole muscle car.
  if (style == CarStyle.muscle) {
    final stripe = Paint()..color = const Color(0xE6111111);
    canvas.drawRect(Rect.fromLTWH(-w * 0.17, -l / 2, w * 0.12, l), stripe);
    canvas.drawRect(Rect.fromLTWH(w * 0.05, -l / 2, w * 0.12, l), stripe);
    // Hood scoop.
    canvas.drawRRect(
      rr(-w * 0.14, -l * 0.3, w * 0.28, l * 0.09, 2),
      Paint()..color = const Color(0xFF111111),
    );
  }

  // Cabin, as fractions of the length from the centre:
  // windshield top, windshield bottom / roof top, roof bottom, rear glass bottom.
  final (wsTop, roofTop, roofBottom, rearBottom) = switch (style) {
    CarStyle.hatchback => (-0.14, -0.02, 0.3, 0.42),
    CarStyle.sedan => (-0.2, -0.06, 0.18, 0.3),
    CarStyle.suv => (-0.24, -0.12, 0.36, 0.43),
    CarStyle.muscle => (-0.02, 0.1, 0.28, 0.36),
    CarStyle.sports => (-0.1, 0.06, 0.2, 0.26),
  };
  final glass = Paint()..color = const Color(0xE614212E);
  final cabinW = w * 0.78;
  canvas.drawRRect(
    rr(-cabinW / 2, wsTop * l, cabinW, (roofTop - wsTop) * l, 4),
    glass,
  );
  canvas.drawRRect(
    rr(-cabinW / 2, roofTop * l, cabinW, (roofBottom - roofTop) * l, 3),
    Paint()..color = Color.lerp(color, Colors.black, 0.15)!,
  );
  canvas.drawRRect(
    rr(-cabinW / 2, roofBottom * l, cabinW, (rearBottom - roofBottom) * l, 3),
    glass,
  );

  if (style == CarStyle.suv) {
    // Roof rack.
    final rack = Paint()
      ..color = const Color(0xFF424242)
      ..strokeWidth = 2;
    for (final f in [0.0, 0.12, 0.24]) {
      canvas.drawLine(Offset(-cabinW / 2 + 2, f * l), Offset(cabinW / 2 - 2, f * l), rack);
    }
    // Spare wheel on the back.
    canvas.drawCircle(Offset(0, l / 2 - 2), w * 0.18, wheel);
  }

  if (style == CarStyle.muscle) {
    // Rear spoiler lip.
    canvas.drawRect(
      Rect.fromLTWH(-w / 2 + 2, l / 2 - 4, w - 4, 3),
      Paint()..color = const Color(0xFF111111),
    );
  }

  // Headlights and taillights.
  final head = Paint()..color = const Color(0xFFFFF59D);
  canvas.drawRRect(rr(-w / 2 + 3, -l / 2 + 1, w * 0.22, 3, 1.5), head);
  canvas.drawRRect(rr(w / 2 - 3 - w * 0.22, -l / 2 + 1, w * 0.22, 3, 1.5), head);
  final tail = Paint()
    ..color = braking ? const Color(0xFFFF1744) : const Color(0xFFB71C1C);
  canvas.drawRRect(rr(-w / 2 + 3, l / 2 - 4, w * 0.2, 3, 1.5), tail);
  canvas.drawRRect(rr(w / 2 - 3 - w * 0.2, l / 2 - 4, w * 0.2, 3, 1.5), tail);
}

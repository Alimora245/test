import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'car_art.dart';
import 'world.dart';

/// How the camera looks at the world.
enum CameraMode {
  /// Behind the car, turning with it, with 3D buildings.
  chase,

  /// Straight down from above, north always up.
  topDown,
}

/// A mission marker to draw on the ground.
class Marker {
  const Marker(this.x, this.y, this.color, {this.current = true});

  final double x;
  final double y;
  final Color color;
  final bool current;
}

const _asphalt = Color(0xFF3C4048);
const _sidewalkColor = Color(0xFFB0B4BA);
const _plaza = Color(0xFF8E9298);
const _grass = Color(0xFF5DA84A);
const _grassDark = Color(0xFF4A8F3A);
const _water = Color(0xFF3D8BD9);
const _waterLight = Color(0xFF6FB0F0);
const _treeDark = Color(0xFF2E6B2A);
const _treeLight = Color(0xFF3F8A37);

const _buildingColors = [
  Color(0xFFE57373),
  Color(0xFF7986CB),
  Color(0xFFFFB74D),
  Color(0xFF81C784),
  Color(0xFFBA68C8),
  Color(0xFFA1887F),
];

/// Draws the part of the world around the car.
///
/// In [CameraMode.chase] the view turns with the car and buildings and trees
/// are drawn with height, as if seen by a camera [cameraHeight] units above
/// the car.
class WorldPainter extends CustomPainter {
  WorldPainter({
    required this.world,
    required this.zoom,
    required this.mode,
    required this.playerColor,
    required this.braking,
    this.target,
    this.markers = const [],
  });

  static const double cameraHeight = 1100;

  final OpenWorld world;
  final double zoom;
  final CameraMode mode;
  final Color playerColor;
  final bool braking;
  final (double, double)? target;
  final List<Marker> markers;

  late double _camX;
  late double _camY;

  /// Where a point [h] units above the ground at ([x], [y]) appears, in
  /// ground coordinates.
  Offset _lift(double x, double y, double h) {
    if (mode == CameraMode.topDown) return Offset(x, y);
    final f = cameraHeight / (cameraHeight - h);
    return Offset(_camX + (x - _camX) * f, _camY + (y - _camY) * f);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final car = world.car;
    _camX = car.x;
    _camY = car.y;
    canvas.drawRect(Offset.zero & size, Paint()..color = _asphalt);

    canvas.save();
    final anchorY = mode == CameraMode.chase ? size.height * 0.64 : size.height / 2;
    canvas.translate(size.width / 2, anchorY);
    canvas.scale(zoom);
    if (mode == CameraMode.chase) canvas.rotate(-car.heading);
    canvas.translate(-car.x, -car.y);

    // Everything within this distance of the car may be on screen.
    final reach = Offset(size.width, size.height).distance / zoom;
    final bx0 = OpenWorld.cellOf(car.x - reach);
    final bx1 = OpenWorld.cellOf(car.x + reach);
    final by0 = OpenWorld.cellOf(car.y - reach);
    final by1 = OpenWorld.cellOf(car.y + reach);

    final blocks = <Block>[
      for (var by = by0; by <= by1; by++)
        for (var bx = bx0; bx <= bx1; bx++) world.blockAt(bx, by),
    ];

    for (final block in blocks) {
      _drawGround(canvas, block);
    }
    for (final block in blocks) {
      _drawLaneMarkings(canvas, block);
    }
    for (final block in blocks) {
      if (block.hasCoin && !world.isCollected(block.bx, block.by)) {
        _drawCoin(canvas, block.coinX!, block.coinY!);
      }
    }
    for (final m in markers) {
      _drawMarker(canvas, m);
    }

    for (final t in world.traffic) {
      canvas.save();
      canvas.translate(t.x, t.y);
      canvas.rotate(t.heading);
      paintCar(canvas, t.model, Color(t.color), braking: t.speed < t.cruise * 0.5);
      canvas.restore();
    }

    canvas.save();
    canvas.translate(car.x, car.y);
    canvas.rotate(car.heading);
    paintCar(canvas, world.model, playerColor, braking: braking);
    canvas.restore();

    _drawTargetArrow(canvas);

    // Tall things last, farthest first, so nearer ones cover them.
    final tall = <(double, void Function())>[];
    for (final block in blocks) {
      for (final b in block.buildings) {
        final cx = (b.box.left + b.box.right) / 2;
        final cy = (b.box.top + b.box.bottom) / 2;
        tall.add((_dist2(cx, cy), () => _drawBuilding(canvas, b)));
      }
      for (final t in block.trees) {
        tall.add((_dist2(t.x, t.y), () => _drawTree(canvas, t)));
      }
    }
    tall.sort((a, b) => b.$1.compareTo(a.$1));
    for (final (_, draw) in tall) {
      draw();
    }

    canvas.restore();
  }

  double _dist2(double x, double y) {
    final dx = x - _camX;
    final dy = y - _camY;
    return dx * dx + dy * dy;
  }

  Rect _rect(Box b) => Rect.fromLTRB(b.left, b.top, b.right, b.bottom);

  void _drawGround(Canvas canvas, Block block) {
    final interior = _rect(block.interior);
    canvas.drawRRect(
      RRect.fromRectAndRadius(interior, const Radius.circular(18)),
      Paint()..color = _sidewalkColor,
    );
    final inner = interior.deflate(OpenWorld.sidewalk);

    switch (block.kind) {
      case BlockKind.city:
        canvas.drawRect(inner, Paint()..color = _plaza);
        // Building shadows on the ground.
        for (final b in block.buildings) {
          final shift = math.min(40.0, b.height * 0.12);
          canvas.drawRect(
            _rect(b.box).shift(Offset(shift, shift)),
            Paint()..color = Colors.black26,
          );
        }
      case BlockKind.park:
        canvas.drawRect(inner, Paint()..color = _grass);
        canvas.drawCircle(
          inner.center,
          inner.shortestSide * 0.3,
          Paint()..color = _grassDark,
        );
        final path = Paint()
          ..color = const Color(0xFFD7C9A7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10;
        canvas.drawLine(inner.topCenter, inner.bottomCenter, path);
        canvas.drawLine(inner.centerLeft, inner.centerRight, path);
        for (final t in block.trees) {
          canvas.drawCircle(
            Offset(t.x + 8, t.y + 8),
            t.radius,
            Paint()..color = Colors.black26,
          );
        }
      case BlockKind.lake:
        canvas.drawRect(inner, Paint()..color = _grass);
        final water = block.water;
        if (water != null) {
          final rect = _rect(water);
          canvas.drawRRect(
            RRect.fromRectAndRadius(rect, const Radius.circular(60)),
            Paint()..color = _water,
          );
          final ripple = math.sin(world.time * 2) * 6;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              rect.deflate(40 + ripple),
              const Radius.circular(40),
            ),
            Paint()
              ..color = _waterLight
              ..style = PaintingStyle.stroke
              ..strokeWidth = 4,
          );
        }
    }
  }

  /// Dashed centre lines on the road segments at the block's left and top,
  /// plus zebra crossings at the junction.
  void _drawLaneMarkings(Canvas canvas, Block block) {
    const dash = 30.0;
    const gap = 24.0;
    const half = OpenWorld.roadWidth / 2;
    final paint = Paint()
      ..color = Colors.white70
      ..strokeWidth = 4;

    final x = block.bx * OpenWorld.blockSize;
    final y = block.by * OpenWorld.blockSize;
    const start = half + 34;
    const end = OpenWorld.blockSize - half - 34;

    for (var d = start; d < end; d += dash + gap) {
      final e = math.min(d + dash, end);
      canvas.drawLine(Offset(x, y + d), Offset(x, y + e), paint);
      canvas.drawLine(Offset(x + d, y), Offset(x + e, y), paint);
    }

    final zebra = Paint()..color = Colors.white54;
    for (var s = -half + 8; s < half - 8; s += 18) {
      // Crossings on the four sides of the junction at (x, y).
      canvas.drawRect(Rect.fromLTWH(x + s, y + half + 4, 10, 22), zebra);
      canvas.drawRect(Rect.fromLTWH(x + s, y - half - 26, 10, 22), zebra);
      canvas.drawRect(Rect.fromLTWH(x + half + 4, y + s, 22, 10), zebra);
      canvas.drawRect(Rect.fromLTWH(x - half - 26, y + s, 22, 10), zebra);
    }
  }

  void _drawCoin(Canvas canvas, double x, double y) {
    final pulse = 0.85 + 0.15 * math.sin(world.time * 5);
    final r = OpenWorld.coinRadius * pulse;
    canvas.drawCircle(Offset(x + 4, y + 4), r, Paint()..color = Colors.black26);
    final c = _lift(x, y, 12);
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFFFFD54F));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = const Color(0xFFFFA000)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  void _drawMarker(Canvas canvas, Marker m) {
    final alpha = m.current ? 1.0 : 0.35;
    final pulse = 1 + 0.08 * math.sin(world.time * 4);
    canvas.drawCircle(
      Offset(m.x, m.y),
      60 * pulse,
      Paint()..color = m.color.withValues(alpha: 0.25 * alpha),
    );
    canvas.drawCircle(
      Offset(m.x, m.y),
      60 * pulse,
      Paint()
        ..color = m.color.withValues(alpha: 0.9 * alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );
    // A glowing column of light, visible from far away.
    for (var h = 40.0; h <= 280; h += 40) {
      canvas.drawCircle(
        _lift(m.x, m.y, h),
        26,
        Paint()..color = m.color.withValues(alpha: (0.3 - h / 1200) * alpha),
      );
    }
  }

  void _drawTargetArrow(Canvas canvas) {
    final t = target;
    if (t == null) return;
    final car = world.car;
    final dx = t.$1 - car.x;
    final dy = t.$2 - car.y;
    if (dx * dx + dy * dy < 200 * 200) return;
    final angle = math.atan2(dy, dx);

    canvas.save();
    canvas.translate(car.x + math.cos(angle) * 80, car.y + math.sin(angle) * 80);
    canvas.rotate(angle);
    final arrow = Path()
      ..moveTo(18, 0)
      ..lineTo(-10, -13)
      ..lineTo(-4, 0)
      ..lineTo(-10, 13)
      ..close();
    canvas.drawPath(arrow, Paint()..color = const Color(0xFFFFEB3B));
    canvas.drawPath(
      arrow,
      Paint()
        ..color = Colors.black54
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.restore();
  }

  void _drawBuilding(Canvas canvas, Building b) {
    final box = b.box;
    final base = _buildingColors[b.colorIndex];

    if (mode == CameraMode.topDown) {
      final rect = _rect(box);
      canvas.drawRect(rect, Paint()..color = base);
      canvas.drawRect(
        rect.deflate(10),
        Paint()..color = Color.lerp(base, Colors.white, 0.25)!,
      );
      return;
    }

    final ground = [
      Offset(box.left, box.top),
      Offset(box.right, box.top),
      Offset(box.right, box.bottom),
      Offset(box.left, box.bottom),
    ];
    final roof = [for (final p in ground) _lift(p.dx, p.dy, b.height)];

    // A wall is visible when the camera is on its outer side.
    final facing = [
      _camY < box.top,
      _camX > box.right,
      _camY > box.bottom,
      _camX < box.left,
    ];
    const shade = [0.35, 0.25, 0.1, 0.3];

    final floorLine = Paint()
      ..color = Colors.black.withValues(alpha: 0.12)
      ..strokeWidth = 2;
    final window = Paint()
      ..color = const Color(0xFFFFF8E1).withValues(alpha: 0.35)
      ..strokeWidth = 5;

    for (var i = 0; i < 4; i++) {
      if (!facing[i]) continue;
      final j = (i + 1) % 4;
      final wall = Path()
        ..moveTo(ground[i].dx, ground[i].dy)
        ..lineTo(ground[j].dx, ground[j].dy)
        ..lineTo(roof[j].dx, roof[j].dy)
        ..lineTo(roof[i].dx, roof[i].dy)
        ..close();
      canvas.drawPath(
        wall,
        Paint()..color = Color.lerp(base, Colors.black, shade[i])!,
      );
      // Rows of windows, one per floor.
      for (var h = 14.0; h < b.height - 8; h += 24) {
        final a = _lift(ground[i].dx, ground[i].dy, h);
        final c = _lift(ground[j].dx, ground[j].dy, h);
        final inset = (c - a) * 0.08;
        canvas.drawLine(a + inset, c - inset, window);
        final fa = _lift(ground[i].dx, ground[i].dy, h + 10);
        final fc = _lift(ground[j].dx, ground[j].dy, h + 10);
        canvas.drawLine(fa, fc, floorLine);
      }
    }

    final roofPath = Path()..addPolygon(roof, true);
    canvas.drawPath(roofPath, Paint()..color = Color.lerp(base, Colors.white, 0.15)!);
    canvas.drawPath(
      roofPath,
      Paint()
        ..color = Color.lerp(base, Colors.black, 0.4)!
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
    // A small box on the roof (AC unit / stairwell).
    final cx = (box.left + box.right) / 2;
    final cy = (box.top + box.bottom) / 2;
    final unit = _lift(cx, cy, b.height + 6);
    final f = cameraHeight / (cameraHeight - b.height);
    canvas.drawRect(
      Rect.fromCenter(center: unit, width: 34 * f, height: 26 * f),
      Paint()..color = Color.lerp(base, Colors.black, 0.25)!,
    );
  }

  void _drawTree(Canvas canvas, Tree t) {
    final top = _lift(t.x, t.y, t.height);
    final f = mode == CameraMode.topDown
        ? 1.0
        : cameraHeight / (cameraHeight - t.height);
    if (mode == CameraMode.chase) {
      canvas.drawLine(
        Offset(t.x, t.y),
        top,
        Paint()
          ..color = const Color(0xFF5D4037)
          ..strokeWidth = 6,
      );
    }
    canvas.drawCircle(top, t.radius * f, Paint()..color = _treeDark);
    canvas.drawCircle(
      top - Offset(t.radius * 0.2, t.radius * 0.2),
      t.radius * 0.6 * f,
      Paint()..color = _treeLight,
    );
  }

  @override
  bool shouldRepaint(covariant WorldPainter oldDelegate) => true;
}

/// A round map of the area around the car.
class MinimapPainter extends CustomPainter {
  MinimapPainter({required this.world, required this.rotate, this.target});

  final OpenWorld world;
  final bool rotate;
  final (double, double)? target;

  static const double range = 1300;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2;
    final center = Offset(size.width / 2, size.height / 2);
    final car = world.car;

    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: center, radius: r)));
    canvas.drawCircle(center, r, Paint()..color = const Color(0xFF9EA3AA));

    canvas.translate(center.dx, center.dy);
    canvas.scale(r / range);
    if (rotate) canvas.rotate(-car.heading);
    canvas.translate(-car.x, -car.y);

    final bx0 = OpenWorld.cellOf(car.x - range * 1.5);
    final bx1 = OpenWorld.cellOf(car.x + range * 1.5);
    final by0 = OpenWorld.cellOf(car.y - range * 1.5);
    final by1 = OpenWorld.cellOf(car.y + range * 1.5);
    for (var by = by0; by <= by1; by++) {
      for (var bx = bx0; bx <= bx1; bx++) {
        final b = world.blockAt(bx, by);
        final i = b.interior;
        canvas.drawRect(
          Rect.fromLTRB(i.left, i.top, i.right, i.bottom),
          Paint()
            ..color = switch (b.kind) {
              BlockKind.city => const Color(0xFF455A64),
              BlockKind.park => const Color(0xFF388E3C),
              BlockKind.lake => const Color(0xFF1E88E5),
            },
        );
      }
    }

    for (final t in world.traffic) {
      canvas.drawCircle(Offset(t.x, t.y), 30, Paint()..color = Colors.white70);
    }

    final tg = target;
    if (tg != null) {
      var dx = tg.$1 - car.x;
      var dy = tg.$2 - car.y;
      final d = math.sqrt(dx * dx + dy * dy);
      const edge = range * 0.88;
      if (d > edge) {
        dx = dx / d * edge;
        dy = dy / d * edge;
      }
      canvas.drawCircle(
        Offset(car.x + dx, car.y + dy),
        90,
        Paint()..color = const Color(0xFFFFEB3B),
      );
    }

    canvas.save();
    canvas.translate(car.x, car.y);
    canvas.rotate(car.heading);
    canvas.drawPath(
      Path()
        ..moveTo(0, -110)
        ..lineTo(75, 80)
        ..lineTo(-75, 80)
        ..close(),
      Paint()..color = const Color(0xFFFF5252),
    );
    canvas.restore();

    canvas.restore();
    canvas.drawCircle(
      center,
      r - 1.5,
      Paint()
        ..color = Colors.white70
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(covariant MinimapPainter oldDelegate) => true;
}

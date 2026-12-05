import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'world.dart';

const _asphalt = Color(0xFF3C4048);
const _sidewalkColor = Color(0xFFB0B4BA);
const _grass = Color(0xFF5DA84A);
const _grassDark = Color(0xFF4A8F3A);
const _water = Color(0xFF3D8BD9);
const _waterLight = Color(0xFF6FB0F0);
const _treeDark = Color(0xFF2E6B2A);
const _treeLight = Color(0xFF3F8A37);
const _carColor = Color(0xFF1E88E5);

const _buildingColors = [
  Color(0xFFE57373),
  Color(0xFF7986CB),
  Color(0xFFFFB74D),
  Color(0xFF81C784),
  Color(0xFFBA68C8),
  Color(0xFFA1887F),
];

/// Draws the part of the world around the car, with the car in the middle.
class WorldPainter extends CustomPainter {
  WorldPainter(this.world, this.zoom);

  final OpenWorld world;
  final double zoom;

  @override
  void paint(Canvas canvas, Size size) {
    final car = world.car;
    canvas.drawRect(Offset.zero & size, Paint()..color = _asphalt);

    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(zoom);
    canvas.translate(-car.x, -car.y);

    final halfW = size.width / 2 / zoom;
    final halfH = size.height / 2 / zoom;
    final bx0 = OpenWorld.cellOf(car.x - halfW);
    final bx1 = OpenWorld.cellOf(car.x + halfW);
    final by0 = OpenWorld.cellOf(car.y - halfH);
    final by1 = OpenWorld.cellOf(car.y + halfH);

    final blocks = <Block>[
      for (var by = by0; by <= by1; by++)
        for (var bx = bx0; bx <= bx1; bx++) world.blockAt(bx, by),
    ];

    for (final block in blocks) {
      _drawBlock(canvas, block);
    }
    for (final block in blocks) {
      _drawLaneMarkings(canvas, block);
    }
    for (final block in blocks) {
      if (block.hasCoin && !world.isCollected(block.bx, block.by)) {
        _drawCoin(canvas, block.coinX!, block.coinY!);
      }
    }
    _drawCar(canvas, car);

    canvas.restore();
  }

  Rect _rect(Box b) => Rect.fromLTRB(b.left, b.top, b.right, b.bottom);

  void _drawBlock(Canvas canvas, Block block) {
    final interior = _rect(block.interior);
    canvas.drawRRect(
      RRect.fromRectAndRadius(interior, const Radius.circular(18)),
      Paint()..color = _sidewalkColor,
    );
    final inner = interior.deflate(OpenWorld.sidewalk);

    switch (block.kind) {
      case BlockKind.city:
        canvas.drawRect(inner, Paint()..color = const Color(0xFF8E9298));
        for (final b in block.buildings) {
          final rect = _rect(b.box);
          final color = _buildingColors[b.colorIndex];
          canvas.drawRect(
            rect.shift(const Offset(8, 8)),
            Paint()..color = Colors.black26,
          );
          canvas.drawRect(rect, Paint()..color = color);
          canvas.drawRect(
            rect.deflate(10),
            Paint()..color = Color.lerp(color, Colors.white, 0.25)!,
          );
        }
      case BlockKind.park:
        canvas.drawRect(inner, Paint()..color = _grass);
        canvas.drawCircle(
          inner.center,
          inner.shortestSide * 0.3,
          Paint()..color = _grassDark,
        );
        for (final t in block.trees) {
          canvas.drawCircle(
            Offset(t.x + 5, t.y + 5),
            t.radius,
            Paint()..color = Colors.black26,
          );
          canvas.drawCircle(Offset(t.x, t.y), t.radius, Paint()..color = _treeDark);
          canvas.drawCircle(
            Offset(t.x - t.radius * 0.2, t.y - t.radius * 0.2),
            t.radius * 0.6,
            Paint()..color = _treeLight,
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

  /// Dashed centre lines on the road segments at the block's left and top.
  void _drawLaneMarkings(Canvas canvas, Block block) {
    const dash = 30.0;
    const gap = 24.0;
    const half = OpenWorld.roadWidth / 2;
    final paint = Paint()
      ..color = Colors.white70
      ..strokeWidth = 4;

    final x = block.bx * OpenWorld.blockSize;
    final y = block.by * OpenWorld.blockSize;
    final start = half + 10;
    final end = OpenWorld.blockSize - half - 10;

    for (var d = start; d < end; d += dash + gap) {
      final e = math.min(d + dash, end);
      canvas.drawLine(Offset(x, y + d), Offset(x, y + e), paint);
      canvas.drawLine(Offset(x + d, y), Offset(x + e, y), paint);
    }
  }

  void _drawCoin(Canvas canvas, double x, double y) {
    final pulse = 0.85 + 0.15 * math.sin(world.time * 5);
    final r = OpenWorld.coinRadius * pulse;
    canvas.drawCircle(Offset(x, y), r, Paint()..color = const Color(0xFFFFD54F));
    canvas.drawCircle(
      Offset(x, y),
      r,
      Paint()
        ..color = const Color(0xFFFFA000)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  void _drawCar(Canvas canvas, Car car) {
    const w = OpenWorld.carWidth;
    const l = OpenWorld.carLength;

    canvas.save();
    canvas.translate(car.x, car.y);
    canvas.rotate(car.heading);

    // Shadow.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: const Offset(4, 4), width: w, height: l),
        const Radius.circular(8),
      ),
      Paint()..color = Colors.black38,
    );
    // Wheels.
    final wheel = Paint()..color = const Color(0xFF1A1A1A);
    for (final dy in [-l * 0.3, l * 0.3]) {
      for (final dx in [-w / 2, w / 2]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(dx, dy), width: 7, height: 12),
            const Radius.circular(2),
          ),
          wheel,
        );
      }
    }
    // Body.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: w, height: l),
        const Radius.circular(8),
      ),
      Paint()..color = _carColor,
    );
    // Windshield and rear window.
    final glass = Paint()..color = const Color(0xCC14212E);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(-w * 0.35, -l * 0.22, w * 0.7, l * 0.16),
        const Radius.circular(3),
      ),
      glass,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(-w * 0.35, l * 0.22, w * 0.7, l * 0.1),
        const Radius.circular(3),
      ),
      glass,
    );
    // Headlights.
    final light = Paint()..color = const Color(0xFFFFF59D);
    canvas.drawCircle(Offset(-w * 0.3, -l / 2 + 3), 3, light);
    canvas.drawCircle(Offset(w * 0.3, -l / 2 + 3), 3, light);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant WorldPainter oldDelegate) => true;
}

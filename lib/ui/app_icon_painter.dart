import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../sim/game.dart';

/// Draws the app icon (designed on a 1024 x 1024 canvas, following the macOS
/// icon grid: an 824 px rounded square with transparent margin).
///
/// Motif: a green circuit board with an oval LED track, a glowing train
/// (warm-white engine with headlight, colourful cars and a fading light
/// trail) and the speed dial in the middle.
///
/// With [fullBleed] the board fills the whole square without shadow or
/// transparent mounting holes (for maskable PWA icons and apple-touch-icon,
/// which the platform crops itself).
class AppIconPainter extends CustomPainter {
  const AppIconPainter({this.fullBleed = false});

  final bool fullBleed;

  static const _maskTop = Color(0xFF13734D);
  static const _maskBottom = Color(0xFF07301F);
  static const _gold = Color(0xFFE0BC62);
  static const _silk = Color(0xFFF2F0E6);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 1024);
    final body = fullBleed
        ? RRect.fromLTRBXY(0, 0, 1024, 1024, 0, 0)
        : const RRect.fromLTRBXY(100, 100, 924, 924, 185, 185);

    // Soft drop shadow.
    if (!fullBleed) {
      canvas.drawRRect(
        body.shift(const Offset(0, 12)),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.45)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
      );
    }

    canvas.saveLayer(const Rect.fromLTWH(0, 0, 1024, 1024), Paint());
    canvas.drawRRect(
      body,
      Paint()
        ..shader = ui.Gradient.linear(
          body.outerRect.topLeft,
          body.outerRect.bottomRight,
          [_maskTop, _maskBottom],
        ),
    );
    // Gentle top highlight.
    canvas.drawRRect(
      body,
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(380, 220),
          620,
          [Colors.white.withValues(alpha: 0.12), Colors.transparent],
        ),
    );
    if (!fullBleed) {
      canvas.drawRRect(
        body.deflate(5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..color = const Color(0xFF4FB386).withValues(alpha: 0.55),
      );
    }

    final leds = _paintTrack(canvas);
    _paintDial(canvas);

    // Mounting holes punched through the board.
    for (final p in fullBleed
        ? const <Offset>[]
        : const [
            Offset(178, 178),
            Offset(846, 178),
            Offset(178, 846),
            Offset(846, 846),
          ]) {
      canvas.drawCircle(p, 26, Paint()..color = _gold);
      canvas.drawCircle(p, 14, Paint()..blendMode = BlendMode.clear);
    }
    canvas.restore();

    _paintTrain(canvas, leds);
  }

  /// Draws the silkscreen rails and LED bodies; returns LED positions and
  /// tangents along the loop.
  List<(Offset, Offset)> _paintTrack(Canvas c) {
    final loop = Path()
      ..addRRect(RRect.fromLTRBXY(232, 232, 792, 792, 170, 170));
    final metric = loop.computeMetrics().first;
    const count = 40;
    final step = metric.length / count;
    final leds = <(Offset, Offset)>[];
    for (var i = 0; i < count; i++) {
      final t = metric.getTangentForOffset(i * step)!;
      leds.add((t.position, t.vector));
    }

    final rail = Paint()
      ..color = _silk.withValues(alpha: 0.7)
      ..strokeWidth = 4.5
      ..style = PaintingStyle.stroke;
    for (final s in [-20.0, 20.0]) {
      c.drawRRect(
          RRect.fromLTRBXY(232, 232, 792, 792, 170, 170).inflate(s), rail);
    }
    final sleeper = Paint()
      ..color = _silk.withValues(alpha: 0.25)
      ..strokeWidth = 9;
    for (final (p, t) in leds) {
      final n = Offset(-t.dy, t.dx);
      c.drawLine(p - n * 28, p + n * 28, sleeper);
    }
    for (final (p, t) in leds) {
      c.save();
      c.translate(p.dx, p.dy);
      c.rotate(math.atan2(t.dy, t.dx));
      c.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-21, -12, 42, 24),
          const Radius.circular(4),
        ),
        Paint()..color = Colors.black.withValues(alpha: 0.35),
      );
      c.drawRect(const Rect.fromLTWH(-20, -11, 8, 22), Paint()..color = _gold);
      c.drawRect(const Rect.fromLTWH(12, -11, 8, 22), Paint()..color = _gold);
      c.drawRect(const Rect.fromLTWH(-12, -11, 24, 22),
          Paint()..color = const Color(0xFFE9E3CF));
      c.restore();
    }
    return leds;
  }

  void _paintTrain(Canvas c, List<(Offset, Offset)> leds) {
    // Engine on the top straight heading right, cars trailing behind it.
    const engine = 13;
    final train = <(int, Color, double)>[
      (engine + 1, const Color(0xFFFFE9A8), 0.35), // headlight spill
      (engine, kEngineColor, 1.0),
      (engine - 1, kCarColors[0], 0.95),
      (engine - 2, kCarColors[1], 0.95),
      (engine - 3, kCarColors[2], 0.95),
      (engine - 4, kCarColors[3], 0.95),
      (engine - 5, kCarColors[3], 0.32), // fading trail
      (engine - 6, kCarColors[3], 0.14),
    ];
    for (final (i, color, k) in train) {
      final (p, _) = leds[(i + leds.length) % leds.length];
      c.drawCircle(
        p,
        64,
        Paint()
          ..color = color.withValues(alpha: 0.5 * k)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 30),
      );
      c.drawCircle(
        p,
        32,
        Paint()
          ..color = color.withValues(alpha: 0.85 * k)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      );
    }
    for (final (i, color, k) in train) {
      final (p, t) = leds[(i + leds.length) % leds.length];
      c.save();
      c.translate(p.dx, p.dy);
      c.rotate(math.atan2(t.dy, t.dx));
      final bodyColor = Color.lerp(color, Colors.white, 0.18)!;
      c.drawRect(
        const Rect.fromLTWH(-15, -14, 30, 28),
        Paint()..color = bodyColor.withValues(alpha: k),
      );
      c.drawRect(
        const Rect.fromLTWH(-7, -6, 14, 12),
        Paint()
          ..color =
              Color.lerp(color, Colors.white, 0.7)!.withValues(alpha: 0.9 * k),
      );
      c.restore();
    }
  }

  void _paintDial(Canvas c) {
    const center = Offset(512, 512);
    const r = 118.0;
    // Tick ring.
    final tick = Paint()
      ..color = _silk.withValues(alpha: 0.85)
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    for (var i = -6; i <= 6; i++) {
      final a = i / 6 * 135 * math.pi / 180 - math.pi / 2;
      final d = Offset(math.cos(a), math.sin(a));
      final len = i == 0 ? 26.0 : (i.abs() == 6 ? 22.0 : 13.0);
      c.drawLine(center + d * (r + 18), center + d * (r + 18 + len), tick);
    }
    c.drawCircle(
      center + const Offset(0, 12),
      r,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
    );
    c.drawCircle(
      center,
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          center - const Offset(36, 44),
          r * 1.5,
          [const Color(0xFF5E6267), const Color(0xFF17181A)],
        ),
    );
    final knurl = Paint()
      ..color = Colors.black.withValues(alpha: 0.5)
      ..strokeWidth = 5;
    for (var i = 0; i < 40; i++) {
      final a = i / 40 * 2 * math.pi;
      final d = Offset(math.cos(a), math.sin(a));
      c.drawLine(center + d * (r - 14), center + d * r, knurl);
    }
    c.drawCircle(
      center,
      r * 0.72,
      Paint()
        ..shader = ui.Gradient.radial(
          center - const Offset(22, 28),
          r,
          [const Color(0xFF7A7E83), const Color(0xFF2B2D30)],
        ),
    );
    // Pointer at "full speed ahead".
    const a = 60 * math.pi / 180;
    final dir = Offset(math.sin(a), -math.cos(a));
    c.drawLine(
      center + dir * (r * 0.12),
      center + dir * (r * 0.64),
      Paint()
        ..color = const Color(0xFFF7F4EA)
        ..strokeWidth = 14
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

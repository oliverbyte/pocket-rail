import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../platform/host_window.dart';
import '../sim/game.dart';
import '../sim/track.dart';
import '../sim/world.dart';

/// Positions of the interactive parts on the card (card units).
class CardLayout {
  static const RRect controlBox = RRect.fromLTRBXY(532, 34, 680, 370, 10, 10);
  static const double columnX = 606;

  static const double modeY0 = 64;
  static const double modeDy = 15;
  static Offset modeLed(int i) => Offset(552, modeY0 + i * modeDy);
  static Rect modeRow(int i) =>
      Rect.fromLTWH(540, modeY0 + i * modeDy - 7.5, 136, modeDy);

  static const Rect dipBody = Rect.fromLTWH(544, 164, 132, 40);
  static Rect dipSwitch(int i) => Rect.fromLTWH(552 + i * 25.0, 169, 16, 30);

  static const List<Offset> buttons = [
    Offset(566, 238),
    Offset(606, 238),
    Offset(646, 238),
  ];
  static const List<String> buttonLabels = ['MODE', 'UNCPL', '?'];
  static const double buttonRadius = 12;

  static const Offset dial = Offset(606, 318);
  static const double dialRadius = 32;
  static const double dialSweep = 135 * math.pi / 180;

  static Offset scoreLed(int i) =>
      Offset(275 - (kScoreLeds - 1) * 8 + i * 16.0, 208);

  static const RRect card = RRect.fromLTRBXY(0, 0, kCardWidth, kCardHeight, 22, 22);

  static Offset turnoutLabel(Track track, Turnout t) {
    final p = track.nodes[t.node].pos;
    final r = track.nodes[t.reverse].pos;
    final away = p - r;
    return p + away / away.distance * 17;
  }
}

/// Live values the painter needs besides the game itself.
class CardScene {
  CardScene(this.game);

  Game game;
  double time = 0;
  int? pressedButton;
}

const _silk = Color(0xFFF2F0E6);
const _copper = Color(0xFF17694B);
const _gold = Color(0xFFD5B05A);
const _maskTop = Color(0xFF105A3D);
const _maskBottom = Color(0xFF09392A);
const _ledOff = Color(0xFFE9E3CF);

class CardPainter extends CustomPainter {
  CardPainter({
    required this.scene,
    required this.scale,
    required this.origin,
    required this.showBack,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final CardScene scene;
  final double scale;
  final Offset origin;
  final bool showBack;

  static final Map<Track, ui.Picture> _frontCache = {};
  static ui.Picture? _backCache;

  Game get game => scene.game;
  World get world => game.world;
  Track get track => game.track;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.scale(scale);
    if (showBack) {
      // The flip transform mirrors the card; un-mirror the back side text.
      canvas.translate(kCardWidth, 0);
      canvas.scale(-1, 1);
      canvas.drawPicture(_backCache ??= _recordBack());
    } else {
      canvas.drawPicture(_frontCache[track] ??= _recordFront(track));
      _paintDynamic(canvas);
    }
    canvas.restore();
  }

  // -----------------------------------------------------------------------
  // Static front (recorded once)
  // -----------------------------------------------------------------------

  static ui.Picture _recordFront(Track track) {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    _paintBoard(c);
    _paintCopper(c, track);
    _paintSilkTrack(c, track);
    _paintDecor(c, track);
    _paintControlsStatic(c, track);
    _paintLedBodies(c, track);
    return rec.endRecording();
  }

  static void _paintBoard(Canvas c) {
    // Drop shadow.
    c.drawRRect(
      CardLayout.card.shift(const Offset(0, 5)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );
    c.saveLayer(const Rect.fromLTWH(-20, -20, kCardWidth + 40, kCardHeight + 40), Paint());
    c.drawRRect(
      CardLayout.card,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          const Offset(kCardWidth, kCardHeight),
          [_maskTop, _maskBottom],
        ),
    );
    c.drawRRect(
      CardLayout.card.deflate(1),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = const Color(0xFF3B8F69).withValues(alpha: 0.7),
    );
    // Mounting holes: real holes, the desktop shows through.
    for (final p in const [
      Offset(16, 16),
      Offset(kCardWidth - 16, 16),
      Offset(16, kCardHeight - 16),
      Offset(kCardWidth - 16, kCardHeight - 16),
    ]) {
      c.drawCircle(p, 8, Paint()..color = _gold);
      c.drawCircle(p, 4.6, Paint()..blendMode = BlendMode.clear);
    }
    c.restore();
  }

  static void _paintCopper(Canvas c, Track track) {
    // Subtle copper pour hatching in the yard area.
    final hatch = Paint()
      ..color = _copper.withValues(alpha: 0.35)
      ..strokeWidth = 0.8;
    c.save();
    c.clipRRect(RRect.fromLTRBR(92, 300, 455, 352, const Radius.circular(10)));
    for (var x = 60.0; x < 520; x += 7) {
      c.drawLine(Offset(x, 300), Offset(x + 52, 352), hatch);
    }
    c.restore();
    final trace = Paint()
      ..color = _copper
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // LED data chain along the track.
    for (final (a, b) in track.edges) {
      c.drawLine(track.nodes[a].pos, track.nodes[b].pos, trace);
    }
    // Bus from the MCU to the controls column.
    const chip = Offset(405, 160);
    for (var k = 0; k < 6; k++) {
      final y0 = chip.dy - 15 + k * 6.0;
      final y1 = 150 + k * 22.0;
      final path = Path()
        ..moveTo(chip.dx + 24, y0)
        ..lineTo(470 + k * 4.0, y0)
        ..lineTo(470 + k * 4.0 + (y1 - y0).abs() * 0.0, y1)
        ..lineTo(524, y1);
      c.drawPath(path, trace..strokeWidth = 1.6);
      _via(c, Offset(524, y1));
    }
    for (var k = 0; k < 5; k++) {
      final x0 = chip.dx - 15 + k * 7.5;
      final path = Path()
        ..moveTo(x0, chip.dy + 24)
        ..lineTo(x0, 196 - k * 2.0)
        ..lineTo(x0 - 30 - k * 6, 226 - k * 2.0);
      c.drawPath(path, trace..strokeWidth = 1.4);
      _via(c, Offset(x0 - 30 - k * 6, 226 - k * 2.0));
    }
    for (var k = 0; k < 4; k++) {
      final x0 = chip.dx - 12 + k * 8.0;
      final path = Path()
        ..moveTo(x0, chip.dy - 24)
        ..lineTo(x0, 112 - k * 3.0)
        ..lineTo(x0 + 18 + k * 3, 94 - k * 3.0);
      c.drawPath(path, trace..strokeWidth = 1.4);
      _via(c, Offset(x0 + 18 + k * 3, 94 - k * 3.0));
    }
  }

  static void _via(Canvas c, Offset p) {
    c.drawCircle(p, 2.8, Paint()..color = _gold.withValues(alpha: 0.85));
    c.drawCircle(p, 1.2, Paint()..color = const Color(0xFF062519));
  }

  static void _paintSilkTrack(Canvas c, Track track) {
    final rail = Paint()
      ..color = _silk.withValues(alpha: 0.62)
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round;
    final sleeper = Paint()
      ..color = _silk.withValues(alpha: 0.22)
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.butt;

    for (final n in track.nodes) {
      final nrm = Offset(-n.tangent.dy, n.tangent.dx);
      c.drawLine(n.pos - nrm * 7.5, n.pos + nrm * 7.5, sleeper);
    }
    for (final (a, b) in track.edges) {
      final pa = track.nodes[a].pos;
      final pb = track.nodes[b].pos;
      final d = pb - pa;
      final nrm = Offset(-d.dy, d.dx) / d.distance;
      for (final s in [-5.0, 5.0]) {
        c.drawLine(pa + nrm * s, pb + nrm * s, rail);
      }
    }
    // Buffer stops.
    final bufferPaint = Paint()
      ..color = _silk.withValues(alpha: 0.85)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    for (final n in track.nodes.where((n) => n.isBuffer)) {
      final prev = track.nodes[n.neighbors.first].pos;
      final away = (n.pos - prev) / (n.pos - prev).distance;
      final nrm = Offset(-away.dy, away.dx);
      final p = n.pos + away * 10;
      c.drawLine(p - nrm * 7, p + nrm * 7, bufferPaint);
      c.drawLine(p - nrm * 5, p - nrm * 5 - away * 6, bufferPaint..strokeWidth = 1.4);
      c.drawLine(p + nrm * 5, p + nrm * 5 - away * 6, bufferPaint);
      bufferPaint.strokeWidth = 2.6;
      final label = n.section;
      _text(c, label, p + away * 11, size: 10, bold: true);
    }
    // Uncoupling magnets: exposed gold pads under the LED.
    for (final n in track.nodes.where((n) => n.magnet)) {
      c.save();
      c.translate(n.pos.dx, n.pos.dy);
      c.rotate(math.atan2(n.tangent.dy, n.tangent.dx));
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 15, height: 12),
          const Radius.circular(2),
        ),
        Paint()..color = _gold.withValues(alpha: 0.9),
      );
      c.restore();
    }
    for (final t in track.turnouts) {
      final p = CardLayout.turnoutLabel(track, t);
      final r = track.nodes[t.reverse].pos;
      final side = (p - r);
      _text(c, t.label, p + side / side.distance * 11, size: 8, bold: true);
    }
  }

  static void _paintDecor(Canvas c, Track track) {
    _text(c, 'POCKET RAIL', const Offset(275, 104), size: 19, bold: true, spacing: 4);
    _text(c, 'LED MODEL RAILWAY  ·  SCALE 1:2175', const Offset(275, 124), size: 7, spacing: 1.2);
    _text(c, 'SCORE', const Offset(275, 194), size: 6.5, spacing: 2, alpha: 0.7);

    final silk = Paint()
      ..color = _silk.withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    // Little station building.
    const base = Offset(108, 172);
    final house = Path()
      ..moveTo(base.dx, base.dy)
      ..lineTo(base.dx, base.dy - 26)
      ..lineTo(base.dx + 32, base.dy - 42)
      ..lineTo(base.dx + 64, base.dy - 26)
      ..lineTo(base.dx + 64, base.dy)
      ..close();
    c.drawPath(house, silk);
    c.drawRect(Rect.fromLTWH(base.dx + 26, base.dy - 16, 12, 16), silk);
    for (final x in [base.dx + 8, base.dx + 46]) {
      c.drawRect(Rect.fromLTWH(x, base.dy - 20, 10, 9), silk);
    }
    c.drawCircle(Offset(base.dx + 32, base.dy - 31), 4, silk);
    _text(c, 'STATION', Offset(base.dx + 32, base.dy + 9), size: 7, bold: true, spacing: 1.5);
    // Trees.
    for (final p in const [Offset(196, 160), Offset(210, 150), Offset(186, 147)]) {
      c.drawCircle(p, 7, silk);
      c.drawLine(p + const Offset(0, 7), p + const Offset(0, 13), silk);
    }

    // MCU.
    const chip = Offset(405, 160);
    final pin = Paint()..color = const Color(0xFFBFC4C8);
    for (var i = 0; i < 7; i++) {
      final o = -18 + i * 6.0;
      c.drawRect(Rect.fromCenter(center: chip + Offset(o, -23), width: 2.5, height: 5), pin);
      c.drawRect(Rect.fromCenter(center: chip + Offset(o, 23), width: 2.5, height: 5), pin);
      c.drawRect(Rect.fromCenter(center: chip + Offset(-23, o), width: 5, height: 2.5), pin);
      c.drawRect(Rect.fromCenter(center: chip + Offset(23, o), width: 5, height: 2.5), pin);
    }
    c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromCenter(center: chip, width: 42, height: 42), const Radius.circular(2.5)),
      Paint()
        ..shader = ui.Gradient.linear(
          chip - const Offset(21, 21),
          chip + const Offset(21, 21),
          [const Color(0xFF2B2D30), const Color(0xFF111214)],
        ),
    );
    c.drawCircle(chip + const Offset(-14, -14), 2, Paint()..color = const Color(0xFF3A3D42));
    _text(c, 'PR-2175', chip + const Offset(0, -2), size: 6, color: const Color(0xFF8E9296));
    _text(c, 'MCU', chip + const Offset(0, 7), size: 5, color: const Color(0xFF8E9296));

    // Small SMD resistors/caps sprinkled around for flavour.
    final smd = Paint()..color = const Color(0xFF26201A);
    for (final p in const [
      Offset(350, 150),
      Offset(350, 166),
      Offset(460, 112),
      Offset(470, 205),
      Offset(232, 225),
      Offset(318, 225),
    ]) {
      c.drawRect(Rect.fromCenter(center: p, width: 9, height: 4.5), smd);
      c.drawRect(Rect.fromCenter(center: p - const Offset(4, 0), width: 2, height: 4.5), Paint()..color = _gold);
      c.drawRect(Rect.fromCenter(center: p + const Offset(4, 0), width: 2, height: 4.5), Paint()..color = _gold);
    }

    // Score LED footprints.
    for (var i = 0; i < kScoreLeds; i++) {
      _ledBody(c, CardLayout.scoreLed(i), 0);
    }

    _text(c, 'REV A · 2026 · NO SCREEN TIME', const Offset(275, 393), size: 6, spacing: 1.5, alpha: 0.55);
  }

  static void _paintControlsStatic(Canvas c, Track track) {
    final silk = Paint()
      ..color = _silk.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    c.drawRRect(CardLayout.controlBox, silk);

    _text(c, 'GAME', const Offset(CardLayout.columnX, 48), size: 7, bold: true, spacing: 2);
    for (var i = 0; i < GameMode.values.length; i++) {
      final p = CardLayout.modeLed(i);
      _ledBody(c, p, 0, small: true);
      _text(c, GameMode.values[i].label, p + const Offset(12, 0), size: 8, align: TextAlign.left, spacing: 1);
    }

    // DIP switch housing.
    _text(c, 'TURNOUTS', const Offset(594, 156), size: 6.5, bold: true, spacing: 1.5);
    _text(c, 'ON', const Offset(653, 156), size: 6, alpha: 0.8);
    c.drawPath(
      Path()
        ..moveTo(662, 158.5)
        ..lineTo(668, 158.5)
        ..lineTo(665, 153.5)
        ..close(),
      Paint()..color = _silk.withValues(alpha: 0.8),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(CardLayout.dipBody, const Radius.circular(3)),
      Paint()..color = const Color(0xFFC62E2E),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(CardLayout.dipBody, const Radius.circular(3)),
      Paint()
        ..style = PaintingStyle.stroke
        ..color = Colors.black.withValues(alpha: 0.35),
    );
    for (var i = 0; i < 5; i++) {
      final r = CardLayout.dipSwitch(i);
      c.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(2)),
        Paint()..color = const Color(0xFF3A0E0E),
      );
      _text(c, i < 4 ? '${i + 1}' : 'C', Offset(r.center.dx, CardLayout.dipBody.bottom + 8), size: 8, bold: true);
    }

    // Tactile buttons.
    for (var i = 0; i < CardLayout.buttons.length; i++) {
      final p = CardLayout.buttons[i];
      c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: p, width: 26, height: 26), const Radius.circular(3)),
        Paint()..color = const Color(0xFFB8BCC0),
      );
      for (final d in const [Offset(-11, -11), Offset(11, -11), Offset(-11, 11), Offset(11, 11)]) {
        c.drawCircle(p + d, 1.6, Paint()..color = const Color(0xFF7A7E82));
      }
      _text(c, CardLayout.buttonLabels[i], p + const Offset(0, 20), size: 7, bold: true, spacing: 1);
    }

    // Dial ring with tick marks.
    const center = CardLayout.dial;
    final tick = Paint()
      ..color = _silk.withValues(alpha: 0.8)
      ..strokeWidth = 1.2;
    for (var i = -6; i <= 6; i++) {
      final a = i / 6 * CardLayout.dialSweep - math.pi / 2;
      final dir = Offset(math.cos(a), math.sin(a));
      final len = i == 0 ? 7.0 : (i.abs() == 6 ? 6.0 : 3.5);
      c.drawLine(center + dir * 37, center + dir * (37 + len), tick);
    }
    _text(c, 'REV', center + const Offset(-42, 40), size: 6.5, bold: true, spacing: 1);
    _text(c, 'FWD', center + const Offset(42, 40), size: 6.5, bold: true, spacing: 1);
    // USB-C port on the right edge.
    c.drawRRect(
      RRect.fromLTRBR(kCardWidth - 9, 98, kCardWidth + 1, 126, const Radius.circular(3)),
      Paint()..color = const Color(0xFFA9AEB3),
    );
    c.drawRRect(
      RRect.fromLTRBR(kCardWidth - 6, 102, kCardWidth, 122, const Radius.circular(2)),
      Paint()..color = const Color(0xFF2A2C2E),
    );
  }

  static void _paintLedBodies(Canvas c, Track track) {
    for (final n in track.nodes) {
      _ledBody(c, n.pos, math.atan2(n.tangent.dy, n.tangent.dx));
    }
    for (final t in track.turnouts) {
      _ledBody(c, CardLayout.turnoutLabel(track, t), 0, small: true);
    }
  }

  static void _ledBody(Canvas c, Offset p, double angle, {bool small = false}) {
    final w = small ? 7.0 : 10.0;
    final h = small ? 4.5 : 5.5;
    c.save();
    c.translate(p.dx, p.dy);
    c.rotate(angle);
    c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: w + 1, height: h + 1), const Radius.circular(1.2)),
      Paint()..color = Colors.black.withValues(alpha: 0.35),
    );
    final pad = Paint()..color = _gold;
    c.drawRect(Rect.fromLTWH(-w / 2, -h / 2, 2, h), pad);
    c.drawRect(Rect.fromLTWH(w / 2 - 2, -h / 2, 2, h), pad);
    c.drawRect(Rect.fromLTWH(-w / 2 + 2, -h / 2, w - 4, h), Paint()..color = _ledOff);
    c.restore();
  }

  static void _text(
    Canvas c,
    String text,
    Offset center, {
    double size = 8,
    bool bold = false,
    double spacing = 0.5,
    double alpha = 1,
    Color color = _silk,
    TextAlign align = TextAlign.center,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'PlexMono',
          fontSize: size,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          letterSpacing: spacing,
          color: color.withValues(alpha: color.a * alpha),
        ),
      ),
      textAlign: align,
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = align == TextAlign.left ? center.dx : center.dx - tp.width / 2;
    tp.paint(c, Offset(dx, center.dy - tp.height / 2));
  }

  // -----------------------------------------------------------------------
  // Dynamic (every frame)
  // -----------------------------------------------------------------------

  void _paintDynamic(Canvas canvas) {
    final t = scene.time;
    final acc = <int, _Acc>{};
    void add(int node, Color color, double w) {
      if (node < 0 || w <= 0) return;
      (acc[node] ??= _Acc()).add(color, w);
    }

    // Background effects first (overwritten visually by trains).
    if (game.celebrate > 0) {
      final k = math.min(1.0, game.celebrate);
      final main = track.sections['main']!;
      for (final n in track.nodes) {
        final idx = main.indexOf(n.id);
        final hue = ((idx < 0 ? n.id * 7 : idx * 9) + t * 420) % 360;
        add(n.id, HSVColor.fromAHSV(1, hue, 0.9, 1).toColor(), 0.55 * k);
      }
    }
    if (game.fail > 0) {
      final k = math.min(1.0, game.fail) * (0.5 + 0.5 * math.sin(t * 18).abs());
      for (final n in track.nodes) {
        add(n.id, const Color(0xFFFF1010), 0.5 * k);
      }
    }
    final occupied = world.occupancy;
    for (final n in game.targetZone) {
      if (!occupied.containsKey(n)) {
        add(n, const Color(0xFF30FF70), 0.16 + 0.1 * math.sin(t * 3.5));
      }
    }
    for (var i = 0; i < game.ghostNodes.length; i++) {
      final n = game.ghostNodes[i];
      if (!occupied.containsKey(n)) {
        final flicker = 0.26 + 0.12 * math.sin(t * 11 + i * 2.1) + 0.06 * math.sin(t * 37 + i);
        add(n, game.ghost[i], flicker);
      }
    }
    for (final f in world.flashes) {
      add(f.node, f.color, f.strength);
    }

    for (final f in world.frames()) {
      final u = f.unit;
      double b;
      switch (u.kind) {
        case UnitKind.engine:
          b = 1;
        case UnitKind.car:
          b = u.marked ? 0.35 + 0.65 * (0.5 + 0.5 * math.sin(t * 7)) : 0.92;
        case UnitKind.bomb:
          b = (t * 5) % 1 < 0.55 ? 1 : 0.12;
        case UnitKind.person:
          b = 0.5 + 0.08 * math.sin(t * 2 + f.node);
      }
      add(f.node, u.color, b * (1 - f.p));
      if (f.to >= 0) add(f.to, u.color, b * f.p);
    }
    add(world.engineHeadlightNode(), const Color(0xFFFFE9A8), 0.2);

    for (final e in acc.entries) {
      final n = track.nodes[e.key];
      _litLed(canvas, n.pos, math.atan2(n.tangent.dy, n.tangent.dx), e.value.color, e.value.intensity);
    }

    // Turnout indicators: green = straight, amber = diverging.
    for (final to in track.turnouts) {
      _litLed(
        canvas,
        CardLayout.turnoutLabel(track, to),
        0,
        to.diverging ? const Color(0xFFFFB000) : const Color(0xFF3CFF6A),
        0.85,
        small: true,
      );
    }

    // Score LEDs.
    for (var i = 0; i < kScoreLeds; i++) {
      final p = CardLayout.scoreLed(i);
      if (game.celebrate > 0) {
        final hue = (i * 45 + t * 500) % 360;
        _litLed(canvas, p, 0, HSVColor.fromAHSV(1, hue, 0.9, 1).toColor(), 0.9);
      } else if (i < game.score) {
        _litLed(canvas, p, 0, game.scoreColor, 0.9);
      }
    }

    // Mode LEDs.
    for (var i = 0; i < GameMode.values.length; i++) {
      if (GameMode.values[i] == game.mode) {
        _litLed(canvas, CardLayout.modeLed(i), 0, const Color(0xFF3CFF6A), 1, small: true);
      }
    }

    _paintDip(canvas);
    _paintButtons(canvas);
    _paintDial(canvas);
  }

  void _litLed(Canvas c, Offset p, double angle, Color color, double intensity, {bool small = false}) {
    final k = intensity.clamp(0.0, 1.0);
    c.drawCircle(
      p,
      small ? 8 : 15,
      Paint()
        ..color = color.withValues(alpha: 0.55 * k)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, small ? 5 : 10)
        ..blendMode = BlendMode.plus,
    );
    c.drawCircle(
      p,
      small ? 4 : 7,
      Paint()
        ..color = color.withValues(alpha: 0.8 * k)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, small ? 2.5 : 4)
        ..blendMode = BlendMode.plus,
    );
    final w = small ? 7.0 : 10.0;
    final h = small ? 4.5 : 5.5;
    c.save();
    c.translate(p.dx, p.dy);
    c.rotate(angle);
    final body = Color.lerp(color, Colors.white, 0.35)!;
    c.drawRect(
      Rect.fromLTWH(-w / 2 + 2, -h / 2, w - 4, h),
      Paint()..color = body.withValues(alpha: k),
    );
    c.drawRect(
      Rect.fromCenter(center: Offset.zero, width: w - 6, height: h - 2.5),
      Paint()..color = Color.lerp(body, Colors.white, 0.6)!.withValues(alpha: k * 0.9),
    );
    c.restore();
  }

  void _paintDip(Canvas c) {
    for (var i = 0; i < 5; i++) {
      final on = i < 4 ? track.turnouts[i].diverging : world.autoCouple;
      final r = CardLayout.dipSwitch(i);
      final knob = Rect.fromLTWH(r.left + 2, on ? r.top + 2 : r.bottom - 15, r.width - 4, 13);
      c.drawRRect(
        RRect.fromRectAndRadius(knob, const Radius.circular(1.5)),
        Paint()..color = const Color(0xFFF4F1EA),
      );
      c.drawLine(
        Offset(knob.left + 2, knob.center.dy),
        Offset(knob.right - 2, knob.center.dy),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.2)
          ..strokeWidth = 1,
      );
    }
  }

  void _paintButtons(Canvas c) {
    for (var i = 0; i < CardLayout.buttons.length; i++) {
      final pressed = scene.pressedButton == i;
      final p = CardLayout.buttons[i] + (pressed ? const Offset(0, 0.8) : Offset.zero);
      c.drawCircle(
        p,
        CardLayout.buttonRadius - (pressed ? 1 : 0),
        Paint()
          ..shader = ui.Gradient.radial(
            p - const Offset(3, 4),
            CardLayout.buttonRadius * 1.3,
            pressed
                ? [const Color(0xFF26282A), const Color(0xFF0B0B0C)]
                : [const Color(0xFF4A4D50), const Color(0xFF121314)],
          ),
      );
    }
  }

  void _paintDial(Canvas c) {
    const center = CardLayout.dial;
    const r = CardLayout.dialRadius;
    final angle = world.dial * CardLayout.dialSweep;
    c.drawCircle(
      center + const Offset(0, 2.5),
      r,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    c.drawCircle(
      center,
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          center - const Offset(10, 12),
          r * 1.4,
          [const Color(0xFF55595D), const Color(0xFF1A1B1D)],
        ),
    );
    c.save();
    c.translate(center.dx, center.dy);
    c.rotate(angle);
    final knurl = Paint()
      ..color = Colors.black.withValues(alpha: 0.45)
      ..strokeWidth = 1.4;
    for (var i = 0; i < 36; i++) {
      final a = i / 36 * 2 * math.pi;
      final d = Offset(math.cos(a), math.sin(a));
      c.drawLine(d * (r - 4), d * r, knurl);
    }
    c.drawCircle(
      Offset.zero,
      r * 0.72,
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(-6, -8),
          r,
          [const Color(0xFF6B6F73), const Color(0xFF2A2C2F)],
        ),
    );
    c.drawLine(
      const Offset(0, -r * 0.15),
      const Offset(0, -r * 0.66),
      Paint()
        ..color = const Color(0xFFF7F4EA)
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round,
    );
    c.restore();
  }

  // -----------------------------------------------------------------------
  // Back side
  // -----------------------------------------------------------------------

  static ui.Picture _recordBack() {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    _paintBoard(c);
    _text(c, 'POCKET RAIL · HOW TO PLAY', const Offset(350, 40), size: 15, bold: true, spacing: 2.5);
    const lines = [
      ('CONTROLS', ''),
      ('DIAL', 'Speed + direction (drag, scroll, arrow keys, space = stop)'),
      ('DIP 1–4', 'Turnouts T1–T4 (keys 1–4) · green = straight, amber = diverging'),
      ('DIP C', 'Auto-coupler on/off (key C) · off = cars are only pushed'),
      ('UNCPL', 'Uncouple over a gold magnet pad (key U)'),
      ('MODE', 'Next game (key M) · R = restart round · H = these rules'),
      ('', ''),
      ('GAMES', ''),
      ('AUTO', 'The train runs by itself – screensaver mode.'),
      ('FREE', 'Free shunting on all tracks.'),
      ('PARK', 'Bring the blinking car into the green zone and stop.'),
      ('GHOST', 'Rebuild the ghost train on track C in the same order.'),
      ('BOMB', 'Dodge the red bomb for 40 s. Loose cars act as shields.'),
      ('DILEMMA', 'A runaway car is coming. Do you throw T4?'),
    ];
    var y = 74.0;
    for (final (k, v) in lines) {
      if (k.isEmpty) {
        y += 6;
        continue;
      }
      if (v.isEmpty) {
        _text(c, k, Offset(60, y), size: 10, bold: true, spacing: 2, align: TextAlign.left, color: _gold);
      } else {
        _text(c, k, Offset(70, y), size: 9.5, bold: true, align: TextAlign.left);
        _text(c, v, Offset(160, y), size: 9.5, align: TextAlign.left, alpha: 0.9);
      }
      y += 19;
    }
    // Credit to the original hardware this app pays tribute to.
    _text(c, 'IDEA & ORIGINAL HARDWARE: LIGHT RAIL BY FUN NAME PRODUCTS', const Offset(350, 346),
        size: 8.5, bold: true, spacing: 1, color: _gold);
    _text(c, 'Thank you! Get the real one: kickstarter.com/projects/funnameproducts', const Offset(350, 362),
        size: 8, spacing: 0.5, alpha: 0.85);
    _text(c, isDesktopWindow ? 'Drag = move window · click = flip back' : 'Click = flip back', const Offset(350, 382),
        size: 7.5, alpha: 0.55, spacing: 1);
    return rec.endRecording();
  }

  @override
  bool shouldRepaint(covariant CardPainter old) =>
      old.showBack != showBack ||
      old.scale != scale ||
      old.origin != origin ||
      old.scene != scene;
}

class _Acc {
  double r = 0, g = 0, b = 0, w = 0;

  void add(Color c, double weight) {
    r += c.r * weight;
    g += c.g * weight;
    b += c.b * weight;
    w += weight;
  }

  double get intensity => math.min(1, w);

  Color get color {
    final k = w <= 0 ? 1 : 1 / w;
    return Color.from(
      alpha: 1,
      red: (r * k).clamp(0, 1),
      green: (g * k).clamp(0, 1),
      blue: (b * k).clamp(0, 1),
    );
  }
}

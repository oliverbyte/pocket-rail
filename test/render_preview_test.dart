import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_rail/sim/game.dart';
import 'package:pocket_rail/sim/track.dart';
import 'package:pocket_rail/ui/card_painter.dart';

/// Renders the card to PNG files for visual checks:
///   PREVIEW_DIR=/tmp/x flutter test test/render_preview_test.dart
void main() {
  final dir = Platform.environment['PREVIEW_DIR'];

  Future<void> loadFont() async {
    final loader = FontLoader('PlexMono');
    for (final f in ['Medium', 'Bold']) {
      final bytes = File('assets/fonts/IBMPlexMono-$f.ttf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }

  Future<void> render(Game game, String name, {double t = 0, bool back = false}) async {
    const scale = 1.6;
    final scene = CardScene(game)..time = t;
    final painter = CardPainter(
      scene: scene,
      scale: scale,
      origin: const Offset(14, 14),
      showBack: back,
      repaint: ValueNotifier(0),
    );
    final size = Size(kCardWidth * scale + 28, kCardHeight * scale + 28);
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF6E7B8B));
    if (back) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    painter.paint(canvas, size);
    final img = await rec.endRecording().toImage(size.width.toInt(), size.height.toInt());
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  }

  testWidgets('render previews', (tester) async {
    if (dir == null) return;
    await tester.runAsync(() async {
      await loadFont();
      final game = Game(Track.standard());
      for (final m in GameMode.values) {
        game.setMode(m);
        for (var i = 0; i < 60 * 3; i++) {
          game.update(1 / 60);
        }
        await render(game, m.name, t: 3);
      }
      await render(game, 'back', back: true);
    });
  });
}

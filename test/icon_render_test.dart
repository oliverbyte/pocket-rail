import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_rail/ui/app_icon_painter.dart';

/// Renders the 1024 px app icon (plus a full-bleed variant `*_full.png`)
/// when ICON_OUT is set:
///   ICON_OUT=/tmp/icon.png flutter test test/icon_render_test.dart
/// (tool/make_icon.sh does this and generates all AppIcon sizes.)
void main() {
  final out = Platform.environment['ICON_OUT'];

  testWidgets('render app icon', (tester) async {
    if (out == null) return;
    await tester.runAsync(() async {
      for (final (painter, file) in [
        (const AppIconPainter(), out),
        (
          const AppIconPainter(fullBleed: true),
          out.replaceFirst('.png', '_full.png')
        ),
      ]) {
        final rec = ui.PictureRecorder();
        painter.paint(Canvas(rec), const Size(1024, 1024));
        final img = await rec.endRecording().toImage(1024, 1024);
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        File(file).writeAsBytesSync(bytes!.buffer.asUint8List());
      }
    });
  });
}

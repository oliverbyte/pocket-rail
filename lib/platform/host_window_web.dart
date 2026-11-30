import 'package:flutter/widgets.dart';

/// False on the web: the browser (or the installed PWA) owns the window.
const bool isDesktopWindow = false;

Future<void> initHostWindow({
  required Size size,
  required Size minimumSize,
  required String title,
  required Color background,
}) async {}

void startWindowDrag() {}

Future<Rect> getWindowBounds() async => Rect.zero;

Future<void> setWindowBounds(Rect bounds) async {}

void addWindowResizeListener(VoidCallback onResized) {}

void removeWindowResizeListener(VoidCallback onResized) {}

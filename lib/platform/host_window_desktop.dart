import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart';

/// True when running in a native desktop window.
const bool isDesktopWindow = true;

Future<void> initHostWindow({
  required Size size,
  required Size minimumSize,
  required String title,
  required Color background,
}) async {
  await windowManager.ensureInitialized();
  // A regular macOS window: title bar with traffic lights (close, minimize,
  // zoom), Dock icon, resizable, can be moved to other desktops (Spaces).
  // The title bar is transparent so the dark desk background runs to the top.
  final options = WindowOptions(
    size: size,
    minimumSize: minimumSize,
    center: true,
    title: title,
    titleBarStyle: TitleBarStyle.hidden,
    backgroundColor: background,
  );
  await windowManager.waitUntilReadyToShow(options, () async {
    await windowManager.setAspectRatio(size.width / size.height);
    await windowManager.show();
    await windowManager.focus();
  });
}

void startWindowDrag() => windowManager.startDragging();

Future<Rect> getWindowBounds() => windowManager.getBounds();

Future<void> setWindowBounds(Rect bounds) => windowManager.setBounds(bounds);

final Map<VoidCallback, WindowListener> _listeners = {};

/// Calls [onResized] after the user finished resizing the window.
void addWindowResizeListener(VoidCallback onResized) {
  final l = _ResizeListener(onResized);
  _listeners[onResized] = l;
  windowManager.addListener(l);
}

void removeWindowResizeListener(VoidCallback onResized) {
  final l = _listeners.remove(onResized);
  if (l != null) windowManager.removeListener(l);
}

class _ResizeListener with WindowListener {
  _ResizeListener(this.callback);

  final VoidCallback callback;

  @override
  void onWindowResized() => callback();
}

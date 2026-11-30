/// Thin abstraction over the native window so the same UI runs as a macOS
/// app (window_manager) and as a web app / PWA (no window to manage).
library;

export 'host_window_web.dart' if (dart.library.io) 'host_window_desktop.dart';

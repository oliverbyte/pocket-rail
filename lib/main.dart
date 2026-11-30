import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import 'sim/game.dart';
import 'ui/rail_card.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await windowManager.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();
  final scale = prefs.getDouble('scale') ?? 1.0;
  final mode = GameMode.values.asNameMap()[prefs.getString('mode')] ?? GameMode.auto;
  final size = windowSizeFor(scale);

  // A regular macOS window: title bar with traffic lights (close, minimize,
  // zoom), Dock icon, resizable, can be moved to other desktops (Spaces).
  // The title bar is transparent so the dark desk background runs to the top.
  final options = WindowOptions(
    size: size,
    minimumSize: windowSizeFor(0.45),
    center: true,
    title: 'Pocket Rail',
    titleBarStyle: TitleBarStyle.hidden,
    backgroundColor: const Color(0xFF16191D),
  );

  await windowManager.waitUntilReadyToShow(options, () async {
    await windowManager.setAspectRatio(size.width / size.height);
    await windowManager.show();
    await windowManager.focus();
  });

  runApp(RailCardApp(initialScale: scale, initialMode: mode));
}

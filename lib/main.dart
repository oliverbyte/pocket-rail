import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'platform/host_window.dart';
import 'sim/game.dart';
import 'ui/rail_card.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();
  final scale = prefs.getDouble('scale') ?? 1.0;
  final mode = GameMode.values.asNameMap()[prefs.getString('mode')] ?? GameMode.auto;

  await initHostWindow(
    size: windowSizeFor(scale),
    minimumSize: windowSizeFor(0.45),
    title: 'Pocket Rail',
    background: kDeskColor,
  );

  runApp(RailCardApp(initialScale: scale, initialMode: mode));
}

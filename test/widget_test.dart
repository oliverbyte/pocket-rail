import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_rail/sim/game.dart';
import 'package:pocket_rail/ui/card_painter.dart';
import 'package:pocket_rail/ui/rail_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const scale = 0.8;
  final geo = cardGeometry(const Size(1000, 600));
  Offset at(Offset card) => geo.origin + card * geo.scale;

  testWidgets('DIP, buttons, dial and keys drive the simulation', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1000, 600);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(const RailCardApp(initialScale: scale, initialMode: GameMode.free));
    await tester.pump(const Duration(milliseconds: 100));

    final state = tester.state(find.byType(RailCard)) as dynamic;
    // ignore: avoid_dynamic_calls
    final Game game = state.debugGame;

    expect(game.track.turnouts[0].diverging, isFalse);
    await tester.tapAt(at(CardLayout.dipSwitch(0).center));
    await tester.pump();
    expect(game.track.turnouts[0].diverging, isTrue);

    await tester.tapAt(at(CardLayout.dipSwitch(4).center));
    await tester.pump();
    expect(game.world.autoCouple, isFalse);

    // Drag the dial to the right -> forward.
    await tester.tapAt(at(CardLayout.dial + const Offset(25, -10)));
    await tester.pump();
    expect(game.world.dial, greaterThan(0.3));

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(game.world.dial, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    expect(game.track.turnouts[1].diverging, isTrue);

    // MODE button cycles to the next mode.
    await tester.tapAt(at(CardLayout.buttons[0]));
    await tester.pump(const Duration(milliseconds: 50));
    expect(game.mode, GameMode.parking);

    // Clicking a mode label selects it directly.
    await tester.tapAt(at(CardLayout.modeRow(4).center));
    await tester.pump(const Duration(milliseconds: 50));
    expect(game.mode, GameMode.bomb);

    await tester.pump(const Duration(seconds: 1));
  });
}

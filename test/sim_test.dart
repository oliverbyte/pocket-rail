import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_rail/sim/game.dart';
import 'package:pocket_rail/sim/track.dart';
import 'package:pocket_rail/sim/world.dart';

void run(World w, double seconds) {
  for (var t = 0.0; t < seconds; t += 1 / 60) {
    w.update(1 / 60);
  }
}

void main() {
  final track = Track.standard();

  test('layout has a closed loop, 4 turnouts and buffer stops', () {
    expect(track.turnouts.length, 4);
    final main = track.sections['main']!;
    expect(main.length, greaterThan(60));
    for (final s in ['A', 'B', 'C', 'D']) {
      expect(track.nodes[track.sections[s]!.last].isBuffer, isTrue, reason: s);
    }
    for (final t in track.turnouts) {
      expect(track.nodes[t.node].neighbors.length, 3);
    }
    // every node except buffers / turnouts has exactly 2 neighbours
    for (final n in track.nodes) {
      expect(n.neighbors.length, inInclusiveRange(1, 3));
    }
  });

  test('engine laps the main loop with all turnouts straight', () {
    final w = World(track);
    final main = track.sections['main']!;
    final e = w.place(w.slice('main', 0, 1), [Unit(UnitKind.engine, kEngineColor)]);
    w.dial = 1;
    final visited = <int>{};
    for (var i = 0; i < 60 * 30; i++) {
      w.update(1 / 60);
      visited.add(e.nodes.first);
    }
    expect(visited.containsAll(main), isTrue);
    expect(visited.every((n) => track.nodes[n].section == 'main'), isTrue);
  });

  test('diverging W1 sends the train into siding A to the buffer', () {
    for (final t in track.turnouts) {
      t.diverging = false;
    }
    final w = World(track);
    final t1 = track.turnouts[0];
    w.place([t1.stem, track.next(t1.node, t1.stem)], [Unit(UnitKind.engine, kEngineColor)]);
    expect(w.setTurnout(0, true), isTrue);
    w.dial = 0.6;
    run(w, 20);
    final e = w.engineConsist!;
    expect(e.nodes.first, track.sections['A']!.last);
    run(w, 1);
    expect(e.nodes.first, track.sections['A']!.last, reason: 'stays at buffer');
    track.turnouts[0].diverging = false;
  });

  test('engine couples cars and pulls them back out', () {
    final w = World(track);
    final a = track.sections['A']!;
    final t1 = track.turnouts[0];
    w.place(w.deepEnd('A', 2), [Unit(UnitKind.car, kCarColors[0]), Unit(UnitKind.car, kCarColors[1])]);
    w.place([t1.stem, track.next(t1.node, t1.stem)], [Unit(UnitKind.engine, kEngineColor)]);
    w.setTurnout(0, true);
    w.dial = 0.5;
    run(w, 15);
    expect(w.consists.length, 1, reason: 'cars coupled to engine');
    expect(w.engineConsist!.units.length, 3);
    w.dial = -0.5;
    run(w, 3);
    final e = w.engineConsist!;
    expect(e.units.length, 3);
    expect(e.nodes.contains(a.last), isFalse, reason: 'train left the buffer');
    track.turnouts[0].diverging = false;
  });

  test('couplers off: engine pushes loose car which coasts after stop', () {
    final w = World(track)..autoCouple = false;
    final main = track.sections['main']!;
    w.place([main[10]], [Unit(UnitKind.car, kCarColors[0])], anchor: main[9]);
    final e = w.place([main[8], main[7]], [Unit(UnitKind.engine, kEngineColor)]);
    w.dial = 0.8;
    run(w, 2);
    expect(w.consists.length, 2);
    w.dial = 0;
    run(w, 4);
    final car = w.consists.firstWhere((c) => !c.hasEngine);
    final gap = main.indexOf(car.nodes.first) - main.indexOf(e.nodes.first);
    expect(gap, greaterThan(2), reason: 'car rolled away from the engine');
  });

  test('uncouple at magnet leaves the cars beyond it', () {
    final w = World(track);
    final main = track.sections['main']!;
    final magnet = main.firstWhere((n) => track.nodes[n].magnet);
    final i = main.indexOf(magnet);
    // engine head-first at i-2, cars at i-1 (no), i (magnet), i+1 ... going backwards
    final path = [for (var k = 0; k < 4; k++) main[(i - 1 + k) % main.length]];
    w.place(path, [
      Unit(UnitKind.engine, kEngineColor),
      Unit(UnitKind.car, kCarColors[0]),
      Unit(UnitKind.car, kCarColors[1]),
      Unit(UnitKind.car, kCarColors[2]),
    ]);
    expect(w.uncouple(), isTrue);
    expect(w.consists.length, 2);
    expect(w.engineConsist!.units.length, 2, reason: 'magnet car stays with engine');
  });

  test('all game modes set up and run without errors', () {
    final g = Game(track);
    for (final m in GameMode.values) {
      g.setMode(m);
      g.world.dial = 0.7;
      for (var i = 0; i < 60 * 20; i++) {
        g.update(1 / 60);
      }
    }
  });

  test('dilemma: runaway car reaches the persons', () {
    final g = Game(track)..setMode(GameMode.dilemma);
    for (var i = 0; i < 60 * 12; i++) {
      g.update(1 / 60);
    }
    expect(g.dilemmaHits, 5);
    g.setMode(GameMode.dilemma);
    g.world.setTurnout(3, true);
    for (var i = 0; i < 60 * 12; i++) {
      g.update(1 / 60);
    }
    expect(g.dilemmaHits, 1);
  });
}

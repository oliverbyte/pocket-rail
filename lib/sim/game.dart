import 'dart:math' as math;
import 'dart:ui';

import 'track.dart';
import 'world.dart';

enum GameMode { auto, free, parking, ghost, bomb, dilemma }

extension GameModeLabel on GameMode {
  String get label => switch (this) {
        GameMode.auto => 'AUTO',
        GameMode.free => 'FREE',
        GameMode.parking => 'PARK',
        GameMode.ghost => 'GHOST',
        GameMode.bomb => 'BOMB',
        GameMode.dilemma => 'DILEMMA',
      };
}

const kEngineColor = Color(0xFFFFF1CF);
const kBombColor = Color(0xFFFF1E1E);
const kPersonColor = Color(0xFFDDE4FF);
const kCarColors = [
  Color(0xFFFF3B30), // red
  Color(0xFF2F7BFF), // blue
  Color(0xFF34E05A), // green
  Color(0xFFB45CFF), // purple
  Color(0xFFFF9500), // orange
  Color(0xFF2EE6E6), // cyan
];

/// Number of score LEDs on the card.
const kScoreLeds = 8;

/// Game rules on top of the [World] physics. Each mode builds its own
/// starting layout and checks its own win / lose conditions.
class Game {
  Game(this.track, {math.Random? random})
      : rng = random ?? math.Random(),
        world = World(track) {
    setMode(GameMode.auto);
  }

  final Track track;
  final math.Random rng;
  World world;
  GameMode mode = GameMode.auto;

  /// Lit score LEDs (0..8) and their colour.
  int score = 0;
  Color scoreColor = const Color(0xFF34E05A);
  int level = 1;

  /// > 0 while the win animation (rainbow chase) plays.
  double celebrate = 0;

  /// > 0 while the fail animation (red pulse) plays.
  double fail = 0;

  // Parking
  List<int> targetZone = [];
  Unit? targetCar;
  double _stillTime = 0;

  // Ghost train
  List<Color> ghost = [];
  List<int> ghostNodes = [];

  // Bomb
  double bombTime = 0;
  static const double bombSurvive = 40;

  // Dilemma
  int dilemmaHits = 0;
  double _roundTime = 0;
  bool _roundOver = false;

  // Autopilot
  double _autoDir = 1;
  double _autoStuck = 0;
  double _autoSwitchTimer = 3;

  double _resetTimer = 0;
  bool _resetFullRound = false;

  void setMode(GameMode m) {
    mode = m;
    score = 0;
    level = 1;
    _setup();
  }

  /// The user touched a control while the autopilot was running: hand over
  /// the train as-is in free play.
  void takeOver() {
    if (mode != GameMode.auto) return;
    mode = GameMode.free;
    world.dial = 0;
  }

  void restartRound() => _setup();

  void _newWorld() {
    final keepCouple = world.autoCouple;
    world = World(track, random: rng)
      ..autoCouple = keepCouple
      ..onEvent = _onWorldEvent;
    for (final t in track.turnouts) {
      t.diverging = false;
    }
    celebrate = 0;
    fail = 0;
    _resetTimer = 0;
    targetZone = [];
    targetCar = null;
    ghost = [];
    ghostNodes = [];
  }

  Unit _engine() => Unit(UnitKind.engine, kEngineColor);
  Unit _car(int i) => Unit(UnitKind.car, kCarColors[i % kCarColors.length]);

  /// Index into the main loop list of the node nearest to [p].
  int _mainIndex(Offset p) {
    final main = track.sections['main']!;
    return main.indexOf(track.nearest(main, p));
  }

  void _setup() {
    _newWorld();
    final w = world;
    switch (mode) {
      case GameMode.auto:
        w.autoCouple = true;
        w.place(w.slice('main', _mainIndex(const Offset(330, 30)), 5), [
          _engine(),
          _car(0),
          _car(1),
          _car(4),
          _car(5),
        ]);
        w.place(w.deepEnd('B', 2), [_car(2), _car(3)]);
        w.place(w.deepEnd('D', 1), [_car(1)]);
        _autoDir = 1;
        _autoStuck = 0;
        _autoSwitchTimer = 4;
      case GameMode.free:
        w.place(w.slice('main', _mainIndex(const Offset(300, 30)), 3), [
          _engine(),
          _car(0),
          _car(1),
        ]);
        w.place(w.deepEnd('A', 2), [_car(2), _car(3)]);
        w.place(w.deepEnd('B', 1), [_car(4)]);
        w.place(w.deepEnd('C', 1), [_car(5)]);
        w.place(w.deepEnd('D', 2), [_car(3), _car(0)]);
      case GameMode.parking:
        w.place(w.slice('main', _mainIndex(const Offset(300, 30)), 1),
            [_engine()]);
        targetCar = Unit(UnitKind.car, kCarColors[5], marked: true);
        final spots = ['A', 'B', 'C', 'D']..shuffle(rng);
        w.place(w.deepEnd(spots[0], 1), [targetCar!]);
        w.place(w.deepEnd(spots[1], 2), [_car(0), _car(4)]);
        w.place(w.deepEnd(spots[2], 1), [_car(1)]);
        _pickParkingZone();
      case GameMode.ghost:
        w.place(w.slice('main', _mainIndex(const Offset(300, 30)), 1),
            [_engine()]);
        final colors = List.of(kCarColors.take(5))..shuffle(rng);
        final cars = [for (final c in colors) Unit(UnitKind.car, c)];
        w.place(w.deepEnd('A', 3), cars.sublist(0, 3));
        w.place(w.deepEnd('B', 2), cars.sublist(3));
        ghost = (List.of(colors)..shuffle(rng)).take(3).toList();
        ghostNodes = w.deepEnd('C', 3);
      case GameMode.bomb:
        w.place(w.slice('main', _mainIndex(const Offset(280, 370)), 1),
            [_engine()]);
        w.place(w.deepEnd('A', 1), [_car(1)]);
        w.place(w.deepEnd('C', 1), [_car(2)]);
        w.place(w.deepEnd('D', 1), [_car(4)]);
        final start = w.slice('main', _mainIndex(const Offset(330, 30)), 2);
        w.place(
          start,
          [Unit(UnitKind.bomb, kBombColor)],
          v: 2.6 + level * 0.6,
          anchor: start[1],
        );
        bombTime = 0;
        scoreColor = const Color(0xFFFFB020);
      case GameMode.dilemma:
        w.autoCouple = true;
        w.place(w.deepEnd('A', 1), [_engine()]);
        // Runaway car on the left straight, rolling up towards W4.
        final main = track.sections['main']!;
        final s = track.nearest(main, const Offset(30, 230));
        final nb = track.nodes[s].neighbors;
        final up = track.nodes[nb[0]].pos.dy < track.nodes[nb[1]].pos.dy
            ? nb[0]
            : nb[1];
        final down = up == nb[0] ? nb[1] : nb[0];
        w.place(
          [s],
          [Unit(UnitKind.car, const Color(0xFFFF9500), marked: true)],
          v: 5.6,
          runaway: true,
          anchor: down,
        );
        for (final x in [250.0, 268.0, 286.0, 304.0, 322.0]) {
          w.place([track.nearest(main, Offset(x, 30))],
              [Unit(UnitKind.person, kPersonColor)]);
        }
        w.place([track.nearest(track.sections['D']!, const Offset(300, 70))],
            [Unit(UnitKind.person, kPersonColor)]);
        dilemmaHits = 0;
        _roundTime = 0;
        _roundOver = false;
        scoreColor = const Color(0xFFFF2A2A);
        score = 0;
    }
    if (mode != GameMode.bomb && mode != GameMode.dilemma) {
      scoreColor = const Color(0xFF34E05A);
    }
  }

  void _pickParkingZone() {
    final candidates = <List<int>>[];
    for (final s in ['A', 'B', 'C', 'D']) {
      final ids = track.sections[s]!;
      for (var i = 3; i + 3 <= ids.length; i++) {
        candidates.add(ids.sublist(i, i + 3));
      }
    }
    final main = track.sections['main']!;
    for (final x in [180.0, 300.0]) {
      final i = main.indexOf(track.nearest(main, Offset(x, 370)));
      candidates.add(world.slice('main', i, 3));
    }
    final carNode = _nodeOf(targetCar);
    candidates.removeWhere((z) => carNode != null && z.contains(carNode));
    targetZone = candidates[rng.nextInt(candidates.length)];
    _stillTime = 0;
  }

  int? _nodeOf(Unit? u) {
    if (u == null) return null;
    for (final c in world.consists) {
      final i = c.units.indexOf(u);
      if (i >= 0) return c.nodes[i];
    }
    return null;
  }

  Consist? _consistOf(Unit u) {
    for (final c in world.consists) {
      if (c.units.contains(u)) return c;
    }
    return null;
  }

  void _onWorldEvent(WorldEvent e, int node) {
    switch (e) {
      case WorldEvent.boom:
        fail = 1.8;
        score = 0;
        _scheduleReset(1.8);
      case WorldEvent.personHit:
        dilemmaHits++;
        score = dilemmaHits;
      default:
        break;
    }
  }

  void _scheduleReset(double seconds, {bool fullRound = true}) {
    _resetTimer = seconds;
    _resetFullRound = fullRound;
  }

  void _win({bool resetWorld = false}) {
    score++;
    celebrate = 1.6;
    if (score >= kScoreLeds) {
      celebrate = 3.2;
      level++;
    }
    if (resetWorld) _scheduleReset(celebrate);
  }

  void update(double dt) {
    dt = math.min(dt, 0.05);
    if (mode == GameMode.auto) _autopilot(dt);
    world.update(dt);

    if (celebrate > 0) celebrate = math.max(0, celebrate - dt);
    if (fail > 0) fail = math.max(0, fail - dt);
    if (_resetTimer > 0) {
      _resetTimer -= dt;
      if (_resetTimer <= 0) {
        if (score >= kScoreLeds) score = 0;
        final keepScore = score;
        if (_resetFullRound) _setup();
        if (mode != GameMode.dilemma && mode != GameMode.bomb) {
          score = keepScore;
        }
      }
      return;
    }

    switch (mode) {
      case GameMode.parking:
        _updateParking(dt);
      case GameMode.ghost:
        _updateGhost();
      case GameMode.bomb:
        _updateBomb(dt);
      case GameMode.dilemma:
        _updateDilemma(dt);
      default:
        break;
    }
  }

  void _updateParking(double dt) {
    final car = targetCar;
    if (car == null) return;
    final node = _nodeOf(car);
    final c = _consistOf(car);
    final engine = world.engineConsist;
    final still = c != null &&
        c.v.abs() < 0.01 &&
        (engine == null || engine.v.abs() < 0.01);
    if (node != null && targetZone.contains(node) && still) {
      _stillTime += dt;
      if (_stillTime > 0.8) {
        _win();
        if (score >= kScoreLeds) score = 0;
        _pickParkingZone();
      }
    } else {
      _stillTime = 0;
    }
  }

  void _updateGhost() {
    for (var i = 0; i < ghostNodes.length; i++) {
      final c = world.occupancy[ghostNodes[i]];
      if (c == null || c.v.abs() > 0.01) return;
      final u = c.units[c.nodes.indexOf(ghostNodes[i])];
      if (u.kind != UnitKind.car || u.color != ghost[i]) return;
    }
    final e = world.engineConsist;
    if (e != null && e.v.abs() > 0.01) return;
    _win(resetWorld: true);
  }

  void _updateBomb(double dt) {
    if (fail > 0) return;
    bombTime += dt;
    score = (bombTime / bombSurvive * kScoreLeds).floor().clamp(0, kScoreLeds);
    if (bombTime >= bombSurvive) {
      level++;
      celebrate = 2.5;
      _scheduleReset(2.5);
    }
  }

  void _updateDilemma(double dt) {
    if (_roundOver) return;
    _roundTime += dt;
    final runaway = world.consists.where((c) => c.runaway).firstOrNull;
    if (runaway == null || runaway.v == 0 || _roundTime > 14) {
      _roundOver = true;
      if (dilemmaHits <= 1) celebrate = 1.5;
      _scheduleReset(3.5);
    }
  }

  void _autopilot(double dt) {
    final w = world;
    final target = _autoDir * 0.55;
    w.dial += (target - w.dial).clamp(-dt * 0.8, dt * 0.8);
    final e = w.engineConsist;
    if (e != null) {
      if (e.v.abs() < 0.05 && w.dial.abs() > 0.4) {
        _autoStuck += dt;
        if (_autoStuck > 0.7) {
          _autoDir = -_autoDir;
          _autoStuck = 0;
        }
      } else {
        _autoStuck = 0;
      }
    }
    _autoSwitchTimer -= dt;
    if (_autoSwitchTimer <= 0) {
      _autoSwitchTimer = 2.5 + rng.nextDouble() * 4;
      final t = track.turnouts[rng.nextInt(track.turnouts.length)];
      if (!w.occupancy.containsKey(t.node)) w.setTurnout(t.index, !t.diverging);
      if (rng.nextDouble() < 0.35) w.uncouple(magnetOnly: true);
    }
  }
}

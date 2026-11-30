import 'dart:math' as math;
import 'dart:ui';

import 'track.dart';

enum UnitKind { engine, car, bomb, person }

/// A single LED-sized piece of rolling stock (or a bomb / person marker).
class Unit {
  Unit(this.kind, this.color, {this.marked = false});

  final UnitKind kind;
  final Color color;

  /// Rendered pulsing (parking target car, runaway car).
  bool marked;
}

/// A group of units coupled together and occupying consecutive nodes.
///
/// [nodes] is ordered head-first. Positive velocity moves towards the head.
/// A single-unit consist has no "second node" to define its orientation, so
/// it keeps an [anchor]: the node behind it (-1 if it stands at a buffer).
class Consist {
  Consist(
    this.nodes,
    this.units, {
    this.anchor = -1,
    this.v = 0,
    this.engineFacingHead = true,
    this.runaway = false,
  });

  List<int> nodes;
  List<Unit> units;
  int anchor;

  /// Velocity in nodes per second (sign relative to head direction).
  double v;

  /// Progress (0..1) towards the next node in the direction of [lastDir].
  double progress = 0;
  int lastDir = 0;

  /// Whether the engine's front points to the consist head. The speed dial
  /// always drives the engine "forward" relative to its own front.
  bool engineFacingHead;

  /// Runaway cars never couple (trolley dilemma).
  bool runaway;

  bool get hasEngine => units.any((u) => u.kind == UnitKind.engine);
  bool get isBomb => units.length == 1 && units.first.kind == UnitKind.bomb;
  bool get isPerson =>
      units.length == 1 && units.first.kind == UnitKind.person;
  int get engineIndex => units.indexWhere((u) => u.kind == UnitKind.engine);

  double get mass =>
      units.fold(0.0, (m, u) => m + (u.kind == UnitKind.engine ? 4 : 1));
}

/// A short LED effect independent of rolling stock (sparks, explosions...).
class Flash {
  Flash(this.node, this.color, this.duration);

  final int node;
  final Color color;
  final double duration;
  double t = 0;

  double get strength => (1 - t / duration).clamp(0.0, 1.0);
}

enum WorldEvent { boom, personHit, coupled, uncoupled, blockedSwitch }

/// Per-unit render info: the unit sits on [node] and is [p] of the way to
/// [to] (-1 if not moving).
class LedFrame {
  const LedFrame(this.node, this.to, this.p, this.unit, this.consist);

  final int node;
  final int to;
  final double p;
  final Unit unit;
  final Consist consist;
}

/// The physics simulation: engine acceleration, rolling friction for loose
/// cars, coupling on contact, Newton's-cradle style bumps when couplers are
/// disabled, buffer stops, turnouts and uncoupling magnets.
class World {
  World(this.track, {math.Random? random}) : rng = random ?? math.Random();

  final Track track;
  final math.Random rng;
  final List<Consist> consists = [];
  final Map<int, Consist> occupancy = {};
  final List<Flash> flashes = [];

  /// Speed dial, -1 (full reverse) .. 1 (full forward).
  double dial = 0;

  /// DIP "C": couple automatically when two consists touch.
  bool autoCouple = true;

  void Function(WorldEvent event, int node)? onEvent;

  static const double maxSpeed = 9; // nodes / s
  static const double engineAccel = 7; // nodes / s^2
  static const double carFriction = 1.4;
  static const double runawayFriction = 0.32;

  Consist? get engineConsist {
    for (final c in consists) {
      if (c.hasEngine) return c;
    }
    return null;
  }

  // ---------------------------------------------------------------------
  // Setup helpers
  // ---------------------------------------------------------------------

  /// Places [units] on the contiguous node path [path] (head first).
  Consist place(
    List<int> path,
    List<Unit> units, {
    double v = 0,
    bool engineFacingHead = true,
    bool runaway = false,
    int? anchor,
  }) {
    assert(path.length >= units.length);
    final nodes = path.sublist(0, units.length);
    for (final n in nodes) {
      if (occupancy.containsKey(n)) {
        throw StateError('node $n already occupied');
      }
    }
    final c = Consist(
      nodes,
      List.of(units),
      anchor: anchor ?? (path.length > 1 ? path[1] : -1),
      v: v,
      engineFacingHead: engineFacingHead,
      runaway: runaway,
    );
    consists.add(c);
    for (final n in nodes) {
      occupancy[n] = c;
    }
    return c;
  }

  /// [count] nodes of [section] starting at [start] (wrapping on the loop).
  List<int> slice(String section, int start, int count) {
    final ids = track.sections[section]!;
    final wrap = section == 'main';
    final out = <int>[];
    for (var i = 0; i < count; i++) {
      var idx = start + i;
      if (wrap) {
        idx %= ids.length;
      } else if (idx >= ids.length) {
        break;
      }
      out.add(ids[idx]);
    }
    return out;
  }

  /// Nodes at the buffer end of a siding, buffer first.
  List<int> deepEnd(String section, int count) =>
      track.sections[section]!.reversed.take(count).toList();

  void removeConsist(Consist c) {
    consists.remove(c);
    for (final n in c.nodes) {
      if (occupancy[n] == c) occupancy.remove(n);
    }
  }

  /// Throws turnout [index]. Refused (returns false) while a train stands
  /// on the points.
  bool setTurnout(int index, bool diverging) {
    final t = track.turnouts[index];
    if (t.diverging == diverging) return true;
    if (occupancy.containsKey(t.node)) {
      flashes.add(Flash(t.node, const Color(0xFFFF2020), 0.5));
      onEvent?.call(WorldEvent.blockedSwitch, t.node);
      return false;
    }
    t.diverging = diverging;
    return true;
  }

  // ---------------------------------------------------------------------
  // Simulation
  // ---------------------------------------------------------------------

  void update(double dt) {
    for (final f in flashes) {
      f.t += dt;
    }
    flashes.removeWhere((f) => f.t >= f.duration);

    // The engine moves first so pushed cars react within the same frame.
    final ordered = List.of(consists)
      ..sort((a, b) => (b.hasEngine ? 1 : 0) - (a.hasEngine ? 1 : 0));
    for (final c in ordered) {
      if (!consists.contains(c)) continue;
      _applyForces(c, dt);
      _advance(c, dt);
    }
  }

  void _applyForces(Consist c, double dt) {
    if (c.isPerson) {
      c.v = 0;
      return;
    }
    if (c.isBomb) return; // constant speed
    if (c.hasEngine) {
      final target = dial * maxSpeed * (c.engineFacingHead ? 1 : -1);
      final accel = engineAccel / (1 + 0.12 * (c.units.length - 1));
      final maxDv = accel * dt;
      c.v += (target - c.v).clamp(-maxDv, maxDv);
    } else {
      final f = (c.runaway ? runawayFriction : carFriction) * dt;
      c.v = c.v.abs() <= f ? 0 : c.v - f * c.v.sign;
    }
  }

  void _advance(Consist c, double dt) {
    if (c.v == 0) return;
    final dir = c.v > 0 ? 1 : -1;
    if (c.lastDir != 0 && dir != c.lastDir) {
      // Reversing between two LEDs: snap to the closer one.
      if (c.progress >= 0.5) _step(c, c.lastDir, soft: true);
      c.progress = 0;
    }
    c.lastDir = dir;
    c.progress += c.v.abs() * dt;
    var guard = 0;
    while (c.progress >= 1 && guard++ < 4) {
      if (_step(c, dir)) {
        c.progress -= 1;
      } else {
        c.progress = 0;
        break;
      }
      if (!consists.contains(c)) return;
    }
  }

  int _target(Consist c, int dir, {bool peek = false}) {
    final n = c.nodes.length;
    if (dir > 0) {
      final from = n > 1 ? c.nodes[1] : c.anchor;
      final at = c.nodes[0];
      bool? override;
      if (!peek && c.isBomb && track.isFacing(from, at)) {
        override = rng.nextBool();
      }
      return track.next(from, at, diverge: override);
    }
    if (n > 1) return track.next(c.nodes[n - 2], c.nodes[n - 1]);
    return c.anchor;
  }

  void _move(Consist c, int dir, int target) {
    final old = c.nodes;
    final n = old.length;
    if (dir > 0) {
      if (occupancy[old.last] == c) occupancy.remove(old.last);
      if (n == 1) c.anchor = old[0];
      c.nodes = [target, ...old.take(n - 1)];
    } else {
      if (occupancy[old.first] == c) occupancy.remove(old.first);
      if (n == 1) c.anchor = track.next(old[0], target);
      c.nodes = [...old.skip(1), target];
    }
    occupancy[target] = c;
  }

  bool _step(Consist c, int dir, {bool soft = false}) {
    final target = _target(c, dir);
    if (target < 0) {
      if (!soft) _hitBuffer(c);
      return false;
    }
    final other = occupancy[target];
    if (other == c) return false;
    if (other != null) {
      if (soft) return false;
      return _collide(c, dir, other, target);
    }
    _move(c, dir, target);
    return true;
  }

  void _hitBuffer(Consist c) {
    if (c.isBomb) {
      _reverseSingle(c);
    } else if (c.hasEngine) {
      c.v = 0;
    } else {
      c.v = -c.v * 0.3;
      if (c.v.abs() < 0.4) c.v = 0;
    }
  }

  /// Turns a single-unit consist around in place (keeps v > 0).
  void _reverseSingle(Consist c) {
    c.anchor = track.next(c.anchor, c.nodes[0]);
    c.progress = 0;
    c.lastDir = 1;
  }

  /// Whether the unit touched at [target] is the *tail* of [o], seen from a
  /// consist arriving from node [lead].
  bool _touchesTail(Consist o, int target, int lead) {
    if (o.nodes.length > 1) return o.nodes.last == target;
    return o.anchor == lead;
  }

  bool _collide(Consist c, int dir, Consist o, int target) {
    if (c.isBomb || o.isBomb) {
      final bomb = c.isBomb ? c : o;
      final other = c.isBomb ? o : c;
      if (other.hasEngine) {
        _explode(bomb);
      } else if (c.isBomb) {
        _reverseSingle(c);
      } else {
        c.v = -c.v * 0.3;
      }
      return false;
    }
    if (c.isPerson) return false;
    if (o.isPerson) {
      removeConsist(o);
      flashes.add(Flash(target, const Color(0xFFFF1A1A), 1.6));
      onEvent?.call(WorldEvent.personHit, target);
      c.v *= 0.9;
      _move(c, dir, target);
      return true;
    }

    final lead = dir > 0 ? c.nodes.first : c.nodes.last;
    final onEnd = o.nodes.first == target || o.nodes.last == target;
    if (!onEnd) {
      // Side-on hit in the middle of a train (at a turnout): hard stop.
      c.v = c.hasEngine ? 0 : -c.v * 0.2;
      return false;
    }
    final oTail = _touchesTail(o, target, lead);
    final oDir = oTail ? 1 : -1; // pushing direction in o's frame

    if (autoCouple && !c.runaway && !o.runaway) {
      _merge(c, dir > 0, o, !oTail);
      onEvent?.call(WorldEvent.coupled, target);
      return false;
    }

    final speed = c.v.abs();
    if (c.hasEngine) {
      // Couplers off: the engine shoves the loose cars ahead of it. They
      // keep rolling (and coast away) once the engine slows down.
      if (_push(o, oDir, speed, 0)) {
        _move(c, dir, target);
        return true;
      }
      c.v = 0;
      return false;
    }
    if (o.hasEngine) {
      c.v = -c.v * 0.3;
      if (c.v.abs() < 0.4) c.v = 0;
      return false;
    }

    // Loose car hits loose car: (slightly lossy) elastic collision, the
    // classic Newton's cradle effect.
    final oAlong = o.v * oDir;
    if (oAlong >= speed) return false;
    final m1 = c.mass, m2 = o.mass;
    final v1 = ((m1 - m2) * speed + 2 * m2 * oAlong) / (m1 + m2) * 0.92;
    final v2 = ((m2 - m1) * oAlong + 2 * m1 * speed) / (m1 + m2) * 0.92;
    c.v = v1 * dir;
    o.v = v2 * oDir;
    o.lastDir = oDir;
    o.progress = math.max(o.progress, 0.999);
    return false;
  }

  /// Moves loose consist [o] one node in [dir] (pushing anything ahead of
  /// it), making it at least [speed] fast. Returns false if blocked.
  bool _push(Consist o, int dir, double speed, int depth) {
    if (depth > 24 || o.isPerson || o.isBomb || o.hasEngine) return false;
    if (o.v * dir < speed) o.v = speed * dir;
    o.lastDir = dir;
    o.progress = 0;
    final target = _target(o, dir);
    if (target < 0) {
      o.v = 0;
      return false;
    }
    final ahead = occupancy[target];
    if (ahead == o) return false;
    if (ahead != null) {
      final lead = dir > 0 ? o.nodes.first : o.nodes.last;
      final onEnd = ahead.nodes.first == target || ahead.nodes.last == target;
      if (!onEnd) return false;
      final aDir = _touchesTail(ahead, target, lead) ? 1 : -1;
      if (!_push(ahead, aDir, speed, depth + 1)) {
        o.v = 0;
        return false;
      }
    }
    _move(o, dir, target);
    return true;
  }

  void _merge(Consist c, bool cTouchHead, Consist o, bool oTouchHead) {
    final keep = o.hasEngine ? o : c;
    final other = identical(keep, c) ? o : c;
    final kHead = identical(keep, c) ? cTouchHead : oTouchHead;
    final xHead = identical(keep, c) ? oTouchHead : cTouchHead;
    final factor = kHead == xHead ? -1.0 : 1.0;

    final xNodes = other.nodes;
    final xUnits = other.units;
    if (kHead) {
      final nodes = xHead ? xNodes.reversed.toList() : List.of(xNodes);
      final units = xHead ? xUnits.reversed.toList() : List.of(xUnits);
      keep.nodes = [...nodes, ...keep.nodes];
      keep.units = [...units, ...keep.units];
    } else {
      final nodes = xHead ? List.of(xNodes) : xNodes.reversed.toList();
      final units = xHead ? List.of(xUnits) : xUnits.reversed.toList();
      keep.nodes = [...keep.nodes, ...nodes];
      keep.units = [...keep.units, ...units];
    }
    final total = keep.mass;
    final mOther = other.mass;
    final mKeep = total - mOther;
    keep.v = (keep.v * mKeep + other.v * factor * mOther) / total;
    keep.progress = 0;
    consists.remove(other);
    for (final n in keep.nodes) {
      occupancy[n] = keep;
    }
  }

  /// "UNCPL" button: splits the engine's train at every uncoupling magnet
  /// (the car on the magnet stays with the engine, everything beyond it is
  /// released). Without a joint over a magnet the engine detaches from its
  /// cars, unless [magnetOnly] is set.
  bool uncouple({bool magnetOnly = false}) {
    for (var i = 0; i < track.nodes.length; i++) {
      if (track.nodes[i].magnet) {
        flashes.add(Flash(i, const Color(0xFF3D7CFF), 0.45));
      }
    }
    final e = engineConsist;
    if (e == null || e.nodes.length < 2) return false;
    final ei = e.engineIndex;
    final n = e.nodes.length;
    final cuts = <int>{};
    for (var i = 0; i < n; i++) {
      if (!track.nodes[e.nodes[i]].magnet) continue;
      if (i > ei && i + 1 < n) cuts.add(i);
      if (i < ei && i - 1 >= 0) cuts.add(i - 1);
    }
    if (cuts.isEmpty) {
      if (magnetOnly) return false;
      if (ei > 0) cuts.add(ei - 1);
      if (ei < n - 1) cuts.add(ei);
    }
    _split(e, cuts);
    onEvent?.call(WorldEvent.uncoupled, e.nodes[ei]);
    return true;
  }

  void _split(Consist e, Set<int> cuts) {
    final tailBeyond = _target(e, -1, peek: true);
    removeConsist(e);
    final sorted = cuts.toList()..sort();
    var start = 0;
    for (final cut in [...sorted, e.nodes.length - 1]) {
      if (cut < start) continue;
      final nodes = e.nodes.sublist(start, cut + 1);
      final units = e.units.sublist(start, cut + 1);
      final anchor = nodes.length == 1
          ? (cut + 1 < e.nodes.length ? e.nodes[cut + 1] : tailBeyond)
          : -1;
      final piece = Consist(
        nodes,
        units,
        anchor: anchor,
        v: e.v,
        engineFacingHead: e.engineFacingHead,
      )..lastDir = e.lastDir;
      consists.add(piece);
      for (final n in nodes) {
        occupancy[n] = piece;
      }
      start = cut + 1;
    }
  }

  void _explode(Consist bomb) {
    final center = track.nodes[bomb.nodes.first].pos;
    removeConsist(bomb);
    for (final n in track.nodes) {
      final d = (n.pos - center).distance;
      if (d < 90) {
        flashes.add(Flash(n.id, const Color(0xFFFF5A00), 0.6 + (90 - d) / 60));
      }
    }
    onEvent?.call(WorldEvent.boom, bomb.nodes.first);
  }

  // ---------------------------------------------------------------------
  // Rendering support
  // ---------------------------------------------------------------------

  Iterable<LedFrame> frames() sync* {
    for (final c in consists) {
      final dir = c.v > 0 ? 1 : (c.v < 0 ? -1 : c.lastDir);
      var p = c.progress.clamp(0.0, 1.0);
      var lead = -1;
      if (dir != 0 && p > 0) {
        lead = _target(c, dir, peek: true);
        final occ = lead < 0 ? null : occupancy[lead];
        if (lead < 0 || (occ != null && occ != c)) p = 0;
      } else {
        p = 0;
      }
      final n = c.nodes.length;
      for (var i = 0; i < n; i++) {
        var to = -1;
        if (p > 0) {
          to = dir > 0
              ? (i == 0 ? lead : c.nodes[i - 1])
              : (i == n - 1 ? lead : c.nodes[i + 1]);
        }
        yield LedFrame(c.nodes[i], to, p, c.units[i], c);
      }
    }
  }

  /// The node right in front of the engine (for the headlight glow).
  int engineHeadlightNode() {
    final e = engineConsist;
    if (e == null) return -1;
    final ei = e.engineIndex;
    final n = e.nodes.length;
    final towardHead = e.engineFacingHead;
    if (towardHead) {
      return ei > 0 ? -1 : _target(e, 1, peek: true);
    }
    return ei < n - 1 ? -1 : _target(e, -1, peek: true);
  }
}

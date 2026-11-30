import 'dart:math' as math;
import 'dart:ui';

/// Card dimensions in "card units" (the painter scales these to the window).
/// The aspect ratio matches a business card (85 x 55 mm, roughly 7:4).
const double kCardWidth = 700;
const double kCardHeight = 400;

/// Distance between two neighbouring track LEDs in card units.
const double kLedSpacing = 18;

/// One LED position on the track. The whole layout is a graph of these
/// nodes; trains hop from node to node (and cross-fade in between).
class TrackNode {
  TrackNode(this.id, this.pos, this.tangent, this.section);

  final int id;
  final Offset pos;

  /// Unit vector along the track at this LED (used to rotate the LED
  /// package and draw the rails / sleepers).
  final Offset tangent;

  /// Name of the track piece this node belongs to ('main', 'A', 'B', ...).
  final String section;

  final List<int> neighbors = [];

  /// Index into [Track.turnouts] if this node is the points of a turnout.
  int? turnout;

  /// Uncoupling magnet ("UNCPL" button splits trains whose joint sits here).
  bool magnet = false;

  bool get isBuffer => neighbors.length == 1;
}

/// A turnout (railroad switch). Coming from [stem], a train continues to [normal] or
/// [reverse] depending on [diverging]. Coming from either branch it always
/// continues to [stem] (trailing moves "run through" like a spring switch).
class Turnout {
  Turnout({
    required this.index,
    required this.node,
    required this.stem,
    required this.normal,
    required this.reverse,
    required this.label,
  });

  final int index;
  final int node;
  final int stem;
  final int normal;
  final int reverse;
  final String label;
  bool diverging = false;
}

class Track {
  Track._(this.nodes, this.turnouts, this.sections);

  /// The fixed layout printed on the card: an oval main loop, a three-track
  /// yard ladder (A/B/C) inside the bottom of the loop and a long siding (D)
  /// hanging off the top straight.
  factory Track.standard() => _TrackBuilder().buildStandard();

  final List<TrackNode> nodes;
  final List<Turnout> turnouts;

  /// Ordered node lists per track piece. Sidings are ordered from their
  /// turnout towards the buffer stop (last element = buffer).
  final Map<String, List<int>> sections;

  /// The node a train reaches when it moves from [from] onto [at] and keeps
  /// going. Returns -1 at a buffer stop. [diverge] overrides the turnout
  /// setting for facing moves (used by the bomb, which picks randomly).
  int next(int from, int at, {bool? diverge}) {
    final node = nodes[at];
    final ti = node.turnout;
    if (ti != null) {
      final t = turnouts[ti];
      if (from == t.normal || from == t.reverse) return t.stem;
      return (diverge ?? t.diverging) ? t.reverse : t.normal;
    }
    final nb = node.neighbors;
    if (nb.length == 1) return from == nb[0] ? -1 : nb[0];
    return nb[0] == from ? nb[1] : nb[0];
  }

  /// Whether moving from [from] onto [at] is a facing move through a turnout
  /// (i.e. the train has to choose a branch).
  bool isFacing(int from, int at) {
    final ti = nodes[at].turnout;
    return ti != null && turnouts[ti].stem == from;
  }

  int nearest(Iterable<int> ids, Offset p) {
    var best = ids.first;
    var bestD = double.infinity;
    for (final id in ids) {
      final d = (nodes[id].pos - p).distanceSquared;
      if (d < bestD) {
        bestD = d;
        best = id;
      }
    }
    return best;
  }

  /// All undirected edges (a < b) for drawing.
  Iterable<(int, int)> get edges sync* {
    for (final n in nodes) {
      for (final m in n.neighbors) {
        if (n.id < m) yield (n.id, m);
      }
    }
  }
}

class _TrackBuilder {
  final _nodes = <TrackNode>[];
  final _turnouts = <Turnout>[];
  final _sections = <String, List<int>>{};

  int _add(Offset p, Offset tangent, String section) {
    final n = TrackNode(_nodes.length, p, tangent, section);
    _nodes.add(n);
    return n.id;
  }

  void _link(int a, int b) {
    _nodes[a].neighbors.add(b);
    _nodes[b].neighbors.add(a);
  }

  int _nearest(List<int> ids, Offset p) {
    var best = ids.first;
    for (final id in ids) {
      if ((_nodes[id].pos - p).distance < (_nodes[best].pos - p).distance) {
        best = id;
      }
    }
    return best;
  }

  List<int> _addLoop(Path path, String name) {
    final metric = path.computeMetrics().first;
    final count = (metric.length / kLedSpacing).round();
    final step = metric.length / count;
    final ids = <int>[];
    for (var i = 0; i < count; i++) {
      final t = metric.getTangentForOffset(i * step)!;
      ids.add(_add(t.position, t.vector, name));
    }
    for (var i = 0; i < count; i++) {
      _link(ids[i], ids[(i + 1) % count]);
    }
    _sections[name] = ids;
    return ids;
  }

  /// Adds a dead-end branch starting at existing node [from] (which becomes
  /// a turnout). [shape] builds the branch path given the turnout position.
  List<int> _addBranch({
    required int from,
    required String name,
    required String label,
    required Path Function(Offset start) shape,
  }) {
    final start = _nodes[from].pos;
    final metric = shape(start).computeMetrics().first;
    final count = (metric.length / kLedSpacing).floor();
    final step = metric.length / count;
    final ids = <int>[];
    for (var i = 1; i <= count; i++) {
      final t = metric.getTangentForOffset(math.min(i * step, metric.length))!;
      ids.add(_add(t.position, t.vector, name));
    }
    final existing = List<int>.of(_nodes[from].neighbors);
    assert(existing.length == 2, 'turnout node must sit on plain track');
    _link(from, ids.first);
    for (var i = 0; i + 1 < ids.length; i++) {
      _link(ids[i], ids[i + 1]);
    }

    // The stem is the existing neighbour pointing most *away* from the
    // branch; the other one is the straight ("normal") route.
    final dir = _nodes[ids.first].pos - start;
    double cosTo(int n) {
      final d = _nodes[n].pos - start;
      return (d.dx * dir.dx + d.dy * dir.dy) / (d.distance * dir.distance);
    }

    existing.sort((a, b) => cosTo(a).compareTo(cosTo(b)));
    final t = Turnout(
      index: _turnouts.length,
      node: from,
      stem: existing.first,
      normal: existing.last,
      reverse: ids.first,
      label: label,
    );
    _nodes[from].turnout = t.index;
    _turnouts.add(t);
    _sections[name] = ids;
    return ids;
  }

  Path Function(Offset) _ladder(double dx, double dy, double endX) {
    return (s) => Path()
      ..moveTo(s.dx, s.dy)
      ..cubicTo(
        s.dx + dx * 14,
        s.dy + dy * 10,
        s.dx + dx * 28,
        s.dy + dy * 40,
        s.dx + dx * 44,
        s.dy + dy * 40,
      )
      ..lineTo(endX, s.dy + dy * 40);
  }

  Track buildStandard() {
    final loop = Path()
      ..addRRect(
        RRect.fromLTRBR(30, 30, 520, 370, const Radius.circular(60)),
      );
    final main = _addLoop(loop, 'main');

    // Yard ladder: T1 on the bottom straight, T2 on A, T3 on B.
    final t1 = _nearest(main, const Offset(445, 370));
    final a = _addBranch(
      from: t1,
      name: 'A',
      label: 'T1',
      shape: _ladder(-1, -1, 120),
    );
    final t2 = _nearest(a, const Offset(372, 330));
    final b = _addBranch(
      from: t2,
      name: 'B',
      label: 'T2',
      shape: _ladder(-1, -1, 140),
    );
    final t3 = _nearest(b, const Offset(300, 290));
    final c = _addBranch(
      from: t3,
      name: 'C',
      label: 'T3',
      shape: _ladder(-1, -1, 160),
    );

    // Long siding D off the top straight via T4.
    final t4 = _nearest(main, const Offset(125, 30));
    final d = _addBranch(
      from: t4,
      name: 'D',
      label: 'T4',
      shape: _ladder(1, 1, 430),
    );

    for (final (ids, p) in [
      (a, const Offset(335, 330)),
      (b, const Offset(262, 290)),
      (c, const Offset(205, 250)),
      (d, const Offset(205, 70)),
      (main, const Offset(495, 368)),
    ]) {
      _nodes[_nearest(ids, p)].magnet = true;
    }

    return Track._(_nodes, _turnouts, _sections);
  }
}

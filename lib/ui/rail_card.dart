import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../platform/host_window.dart';
import '../sim/game.dart';
import '../sim/track.dart';
import 'card_painter.dart';

/// Background colour around the card ("the desk").
const Color kDeskColor = Color(0xFF16191D);

/// Margins around the card inside the window. On the desktop the top margin
/// leaves room for the (transparent) title bar with the traffic lights.
const double kPadSide = 22;
const double kPadTop = isDesktopWindow ? 34 : 22;
const double kPadBottom = 22;

Size windowSizeFor(double scale) => Size(
      kCardWidth * scale + kPadSide * 2,
      kCardHeight * scale + kPadTop + kPadBottom,
    );

/// Where the card sits inside a window of [size] and how much it is scaled
/// (the card always fits the window, keeping its aspect ratio).
({Offset origin, double scale}) cardGeometry(Size size) {
  final scale = math.max(
    0.1,
    math.min(
      (size.width - kPadSide * 2) / kCardWidth,
      (size.height - kPadTop - kPadBottom) / kCardHeight,
    ),
  );
  final origin = Offset(
    (size.width - kCardWidth * scale) / 2,
    kPadTop + (size.height - kPadTop - kPadBottom - kCardHeight * scale) / 2,
  );
  return (origin: origin, scale: scale);
}

/// Channel shared with macos/Runner/AppDelegate.swift (app menu "Game").
const _channel = MethodChannel('pocket_rail/control');

class RailCardApp extends StatelessWidget {
  const RailCardApp(
      {super.key, required this.initialScale, required this.initialMode});

  final double initialScale;
  final GameMode initialMode;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Pocket Rail',
      theme: ThemeData(scaffoldBackgroundColor: kDeskColor),
      home: RailCard(initialScale: initialScale, initialMode: initialMode),
    );
  }
}

class RailCard extends StatefulWidget {
  const RailCard(
      {super.key, required this.initialScale, required this.initialMode});

  final double initialScale;
  final GameMode initialMode;

  @override
  State<RailCard> createState() => _RailCardState();
}

class _RailCardState extends State<RailCard> with TickerProviderStateMixin {
  final Track _track = Track.standard();
  late final Game _game = Game(_track)..setMode(widget.initialMode);
  late final CardScene _scene = CardScene(_game);
  final ValueNotifier<int> _frame = ValueNotifier(0);
  final FocusNode _focus = FocusNode();

  late final Ticker _ticker;
  Duration _last = Duration.zero;
  late final AnimationController _flip;

  /// Card scale as chosen in the menu / by resizing (persisted).
  late double _scale = widget.initialScale;
  bool _draggingDial = false;

  /// Current card placement in the window (from the last layout).
  Offset _origin = const Offset(kPadSide, kPadTop);
  double _paintScale = 0.8;

  @visibleForTesting
  Game get debugGame => _game;

  @override
  void initState() {
    super.initState();
    _flip = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 520));
    _ticker = createTicker(_onTick)..start();
    _channel.setMethodCallHandler(_onNativeCall);
    addWindowResizeListener(_onWindowResized);
    // The native side may attach its channel slightly after we start.
    Future.delayed(const Duration(milliseconds: 600), _publishState);
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    removeWindowResizeListener(_onWindowResized);
    _ticker.dispose();
    _flip.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    final dt =
        _last == Duration.zero ? 0.0 : (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    _game.update(dt);
    _scene.time += dt;
    _frame.value++;
  }

  // ---------------------------------------------------------------------
  // Native menu integration + persistence
  // ---------------------------------------------------------------------

  Future<Object?> _onNativeCall(MethodCall call) async {
    switch (call.method) {
      case 'setMode':
        _setMode(GameMode.values.byName(call.arguments as String));
      case 'setScale':
        await _setScale((call.arguments as num).toDouble());
      case 'flip':
        _toggleFlip();
      case 'restart':
        _game.restartRound();
      case 'getState':
        return {'mode': _game.mode.name, 'scale': _scale};
    }
    return null;
  }

  Future<void> _publishState() async {
    try {
      await _channel
          .invokeMethod('state', {'mode': _game.mode.name, 'scale': _scale});
    } on MissingPluginException {
      // No native menu (web, tests) – ignore.
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('mode', _game.mode.name);
    await prefs.setDouble('scale', _scale);
  }

  /// The user resized the window: remember the resulting card scale.
  Future<void> _onWindowResized() async {
    final bounds = await getWindowBounds();
    _scale = cardGeometry(bounds.size).scale;
    _publishState();
  }

  void _setMode(GameMode mode) {
    _game.setMode(mode);
    _publishState();
  }

  Future<void> _setScale(double scale) async {
    if (!isDesktopWindow) return;
    final old = await getWindowBounds();
    final newSize = windowSizeFor(scale);
    _scale = scale;
    // Keep the window's center where it was.
    await setWindowBounds(Rect.fromCenter(
      center: old.center,
      width: newSize.width,
      height: newSize.height,
    ));
    _publishState();
  }

  void _toggleFlip() {
    if (_flip.value > 0.5 || _flip.status == AnimationStatus.forward) {
      _flip.reverse();
    } else {
      _flip.forward();
    }
  }

  bool get _showingBack => _flip.value > 0.5;

  // ---------------------------------------------------------------------
  // Controls
  // ---------------------------------------------------------------------

  void _toggleTurnout(int i) {
    _game.takeOver();
    final t = _track.turnouts[i];
    _game.world.setTurnout(i, !t.diverging);
  }

  void _toggleCoupling() {
    _game.takeOver();
    _game.world.autoCouple = !_game.world.autoCouple;
  }

  void _uncouple() {
    _game.takeOver();
    _game.world.uncouple();
  }

  void _nextMode() {
    final values = GameMode.values;
    _setMode(values[(values.indexOf(_game.mode) + 1) % values.length]);
  }

  void _nudgeDial(double delta) {
    _game.takeOver();
    var v = (_game.world.dial + delta).clamp(-1.0, 1.0);
    if (v.abs() < 0.04) v = 0;
    _game.world.dial = v;
  }

  void _setDialFromPoint(Offset p) {
    final d = p - CardLayout.dial;
    final a = math.atan2(d.dx, -d.dy); // 0 at top, clockwise positive
    var v = (a / CardLayout.dialSweep).clamp(-1.0, 1.0);
    if (v.abs() < 0.07) v = 0;
    _game.world.dial = v;
  }

  Offset _toCard(Offset local) => (local - _origin) / _paintScale;

  void _onPointerDown(PointerDownEvent e) {
    _focus.requestFocus();
    if (e.buttons != kPrimaryButton) return;
    final p = _toCard(e.localPosition);

    if (_showingBack) {
      if (CardLayout.card.contains(p)) {
        _toggleFlip();
      } else {
        startWindowDrag();
      }
      return;
    }

    for (var i = 0; i < GameMode.values.length; i++) {
      if (CardLayout.modeRow(i).contains(p)) {
        _setMode(GameMode.values[i]);
        return;
      }
    }
    for (var i = 0; i < 5; i++) {
      if (CardLayout.dipSwitch(i).inflate(4).contains(p)) {
        i < 4 ? _toggleTurnout(i) : _toggleCoupling();
        return;
      }
    }
    for (var i = 0; i < CardLayout.buttons.length; i++) {
      if ((p - CardLayout.buttons[i]).distance <= CardLayout.buttonRadius + 4) {
        _scene.pressedButton = i;
        switch (i) {
          case 0:
            _nextMode();
          case 1:
            _uncouple();
          case 2:
            _toggleFlip();
        }
        return;
      }
    }
    if ((p - CardLayout.dial).distance <= CardLayout.dialRadius + 10) {
      _game.takeOver();
      _draggingDial = true;
      _setDialFromPoint(p);
      return;
    }
    // Anywhere else: move the window (like dragging the title bar).
    startWindowDrag();
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (_draggingDial) _setDialFromPoint(_toCard(e.localPosition));
  }

  void _onPointerUp(PointerEvent e) {
    _draggingDial = false;
    _scene.pressedButton = null;
  }

  void _onPointerSignal(PointerSignalEvent e) {
    if (e is PointerScrollEvent) _nudgeDial(-e.scrollDelta.dy * 0.003);
  }

  void _onPanZoom(PointerPanZoomUpdateEvent e) {
    _nudgeDial(-e.panDelta.dy * 0.004);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    // Leave Cmd shortcuts (Cmd+M minimize, Cmd+Q, ...) to the system menu.
    if (HardwareKeyboard.instance.isMetaPressed) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final repeat = event is KeyRepeatEvent;
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowUp) {
      _nudgeDial(0.08);
    } else if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowDown) {
      _nudgeDial(-0.08);
    } else if (repeat) {
      return KeyEventResult.ignored;
    } else if (key == LogicalKeyboardKey.space) {
      _game.takeOver();
      _game.world.dial = 0;
    } else if (key == LogicalKeyboardKey.digit1) {
      _toggleTurnout(0);
    } else if (key == LogicalKeyboardKey.digit2) {
      _toggleTurnout(1);
    } else if (key == LogicalKeyboardKey.digit3) {
      _toggleTurnout(2);
    } else if (key == LogicalKeyboardKey.digit4) {
      _toggleTurnout(3);
    } else if (key == LogicalKeyboardKey.keyC) {
      _toggleCoupling();
    } else if (key == LogicalKeyboardKey.keyU) {
      _uncouple();
    } else if (key == LogicalKeyboardKey.keyM) {
      _nextMode();
    } else if (key == LogicalKeyboardKey.keyR) {
      _game.restartRound();
    } else if (key == LogicalKeyboardKey.keyH) {
      _toggleFlip();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            final geo = cardGeometry(size);
            _origin = geo.origin;
            _paintScale = geo.scale;
            return Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onPointerDown,
              onPointerMove: _onPointerMove,
              onPointerUp: _onPointerUp,
              onPointerCancel: _onPointerUp,
              onPointerSignal: _onPointerSignal,
              onPointerPanZoomUpdate: _onPanZoom,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0, -0.3),
                    radius: 1.2,
                    colors: [Color(0xFF2A3038), Color(0xFF121418)],
                  ),
                ),
                child: Stack(
                  children: [
                    if (isDesktopWindow)
                      const Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: 28,
                        child: Center(
                          child: Text(
                            'Pocket Rail',
                            style: TextStyle(
                              color: Color(0xFF8A929C),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    AnimatedBuilder(
                      animation: _flip,
                      builder: (context, _) {
                        final angle =
                            Curves.easeInOut.transform(_flip.value) * math.pi;
                        return Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.identity()
                            ..setEntry(3, 2, 0.0011)
                            ..rotateY(angle),
                          child: CustomPaint(
                            size: size,
                            painter: CardPainter(
                              scene: _scene,
                              scale: geo.scale,
                              origin: geo.origin,
                              showBack: angle > math.pi / 2,
                              repaint: _frame,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

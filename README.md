# Pocket Rail

A business-card-sized LED model railway on a circuit board, as a macOS app
built with Flutter. The idea comes from the Kickstarter project "Light Rail – a
business card sized model train layout". The track layout, board design and
games here are original.

Pocket Rail runs in a regular macOS window with a Dock icon. You can minimize
the window and resize it freely (the card scales to fit). You can also move it
to another desktop with Mission Control or via Dock icon → Options → Assign To.
Mode, card size (⌘1–⌘4), the rules (⌘I) and restart (⌘R) are in the **Game**
menu and in the Dock icon's context menu.

## Run

```sh
flutter run -d macos
# or
flutter build macos && open "build/macos/Build/Products/Release/Pocket Rail.app"
```

## Controls

| Control | Mouse | Key |
|---|---|---|
| Dial (speed / direction) | drag, scroll | ←/→ (↑/↓), space = stop |
| DIP 1–4 = turnouts T1–T4 | click | 1–4 |
| DIP C = auto-coupler | click | C |
| UNCPL (uncouple over a gold magnet pad) | click | U |
| MODE (next game) | click, or click a game label | M |
| Back side with the rules | `?` | H |
| Restart round | – | R |
| Move window | drag the title bar or an empty area | – |

Turnout indicator LEDs: green = straight, amber = diverging.

## Modes

* **AUTO**: The train runs by itself. It throws turnouts and picks up and drops
  cars. Touch any control and it switches to FREE without resetting the layout.
* **FREE**: Free shunting.
* **PARK**: Bring the blinking car into the pulsing green zone and stop.
* **GHOST**: Rebuild the flickering ghost train at the end of track C, with the
  cars in the same order.
* **BOMB**: Dodge the red bomb for 40 s. Loose cars act as shields.
* **DILEMMA**: A runaway car is coming. Do you throw T4?

## Physics

The engine accelerates more slowly with every car it pulls. Loose cars roll
out with friction. With the coupler on (C), vehicles couple when they touch.
With the coupler off, the engine only pushes cars, and they keep rolling on
their own. Loose cars bump each other like a Newton's cradle. Buffer stops
bounce cars back. You can't throw a turnout while a vehicle is standing on it.

## Code

* `lib/sim/track.dart`: track graph (LED nodes, turnouts, magnets)
* `lib/sim/world.dart`: physics, coupling, pushing, uncoupling
* `lib/sim/game.dart`: game modes and autopilot
* `lib/ui/card_painter.dart`: board, LEDs, controls, back side
* `lib/ui/rail_card.dart`: input, ticker, card flip, window layout, channel to the app menu
* `macos/Runner/AppDelegate.swift`: "Game" menu and Dock menu (mode, size, rules, restart)
* `lib/ui/app_icon_painter.dart`: draws the app icon (rendered by `tool/make_icon.sh`)

Render preview images: `PREVIEW_DIR=/tmp/x flutter test test/render_preview_test.dart`

Regenerate the app icon: `tool/make_icon.sh`

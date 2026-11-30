# Pocket Rail

A business-card-sized LED model railway on a circuit board, built with
Flutter. It runs as a **macOS app** and as an installable **web app (PWA)**.

> ## 🚂 All credit goes to Light Rail by Fun Name Products
>
> The idea and concept behind this app belong to **Fun Name Products** and
> their Kickstarter project
> **[Light Rail: a business card sized model train layout](https://www.kickstarter.com/projects/funnameproducts/light-rail-a-business-card-sized-model-train-layout/)**.
> All rights to the idea are theirs. That covers the business-card-sized LED
> railway on a circuit board, the speed dial and DIP-switch controls, and the
> built-in games (parking, sorting cars to copy a ghost train, dodging a bomb
> and the trolley problem).
>
> Light Rail is a real piece of hardware: a pocket-sized fidget toy with
> dozens of LEDs, real switches and a real dial, and no screen, app or
> internet connection. It feels better in your hand than any app can.
> **If you enjoy Pocket Rail, please go and look at the original and back or
> buy the hardware version:**
>
> 👉 https://www.kickstarter.com/projects/funnameproducts/light-rail-a-business-card-sized-model-train-layout/
>
> **Thank you, Fun Name Products,** for this charming idea and for making
> something that gets people off their screens. This app is only a small
> tribute to your work.

Pocket Rail is an unofficial, non-commercial fan tribute. It is not affiliated
with, endorsed by or connected to Fun Name Products. The track layout, graphics
and code were made independently for this app.

![Pocket Rail](docs/screenshot.png)

## Get it

* **Web / PWA:** https://oliverbyte.github.io/pocket-rail/
  To install it, use the install button in Chrome/Edge's address bar or
  "Add to Home Screen" in Safari on iOS/iPadOS. It also works offline after the
  first visit.
* **macOS:** download `Pocket-Rail-macOS.zip` from
  [Releases](https://github.com/oliverbyte/pocket-rail/releases), unzip it and
  move `Pocket Rail.app` to Applications. The app is ad-hoc signed, not
  notarized, so on first launch right-click the app → **Open**, or run
  `xattr -dr com.apple.quarantine "/Applications/Pocket Rail.app"`.

On macOS, Pocket Rail runs in a regular window with a Dock icon. You can
minimize the window and resize it freely (the card scales to fit). You can
also move it to another desktop with Mission Control or via Dock icon →
Options → Assign To. Mode, card size (⌘1–⌘4), the rules (⌘I) and restart (⌘R)
are in the **Game** menu and in the Dock icon's context menu.

## Run from source

```sh
flutter run -d macos          # desktop
flutter run -d chrome         # web
flutter build macos --release
flutter build web --release --no-web-resources-cdn --base-href /pocket-rail/
```

Every push to `main` builds the web app and deploys it to GitHub Pages
(`.github/workflows/pages.yml`).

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
| Move window (macOS) | drag the title bar or an empty area | – |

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
* `lib/platform/host_window*.dart`: native window on macOS, no-op on the web
* `macos/Runner/AppDelegate.swift`: "Game" menu and Dock menu (mode, size, rules, restart)
* `web/`: PWA manifest, splash screen, service worker (`pwa_sw.js`), icons
* `lib/ui/app_icon_painter.dart`: draws the app icon (rendered by `tool/make_icon.sh`)

Render preview images: `PREVIEW_DIR=/tmp/x flutter test test/render_preview_test.dart`

Regenerate the app icon: `tool/make_icon.sh`

## License

The source code of this app is licensed under [AGPL-3.0](LICENSE). That
license covers this code only. The idea and concept of Light Rail and its
name belong to
[Fun Name Products](https://www.kickstarter.com/projects/funnameproducts/light-rail-a-business-card-sized-model-train-layout/).
The bundled font IBM Plex Mono is licensed under the
[SIL Open Font License](assets/fonts/OFL.txt).

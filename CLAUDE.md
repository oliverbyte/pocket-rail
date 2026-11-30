# CLAUDE.md

Guidance for Claude Code when working in this repository.

## Project

Pocket Rail is a Flutter app (macOS + web/PWA) that simulates a
business-card-sized LED model railway on a circuit board. It is an
unofficial fan tribute to **Light Rail** by Fun Name Products
(https://www.kickstarter.com/projects/funnameproducts/light-rail-a-business-card-sized-model-train-layout/).
The idea belongs to them. Keep the credit in `README.md`, on the back of the
card (`CardPainter._recordBack`) and in release notes. Don't use the name
"Light Rail" as the app name.

## Conventions

- All code, comments, UI text, docs and commit messages are in **English**.
- On-card text uses the bundled font `PlexMono` (IBM Plex Mono, OFL). It
  lacks some symbols (e.g. ▲, arrows), so draw those as paths instead of
  using glyphs.
- Keep `flutter analyze` clean and `flutter test` green.

## Commands

```sh
flutter run -d macos                 # desktop app
flutter run -d chrome                # web app
flutter analyze
flutter test                         # simulation + widget tests
PREVIEW_DIR=/tmp/x flutter test test/render_preview_test.dart   # card PNGs per mode + back side
tool/make_icon.sh                    # regenerate macOS + web icons from AppIconPainter
flutter build macos --release
flutter build web --release --no-web-resources-cdn --base-href /pocket-rail/
```

Rendering previews is the way to check visuals without screen-recording
permission.

## Architecture

- `lib/sim/` holds the pure simulation (no Flutter widgets) and is fully
  unit-tested.
  - `track.dart`: the layout is a graph of LED nodes. It has a main loop,
    yard sidings A/B/C, siding D, turnouts T1–T4 (stem/normal/reverse) and
    uncoupling magnets. `Track.next(from, at)` gives the node a train reaches
    next.
  - `world.dart`: consists are coupled units on consecutive nodes, ordered
    head first. A single-unit consist keeps its orientation through `anchor`
    (the node behind it). This file also handles velocity, friction, coupling
    on contact (`_merge`), pushing with couplers off (`_push`), Newton's
    cradle collisions, uncoupling at magnets (`uncouple`/`_split`) and the
    per-frame LED cross-fade data (`frames()`).
  - `game.dart`: the game modes AUTO, FREE, PARK, GHOST, BOMB and DILEMMA,
    plus the autopilot, score LEDs and the win/fail animations.
- `lib/ui/`
  - `card_painter.dart`: draws the board. Static parts are recorded once into
    a `Picture`. LEDs, DIP switches, buttons and the dial are painted every
    frame. `CardLayout` holds the hit areas, in card units of 700 × 400.
  - `rail_card.dart`: the widget. It runs the ticker, handles pointer and
    keyboard input, the card flip, the window layout (`cardGeometry`), the
    `pocket_rail/control` method channel to the native menu, and persistence
    via shared_preferences.
  - `app_icon_painter.dart`: the app icon, with a `fullBleed` variant for
    maskable / apple-touch icons.
- `lib/platform/host_window*.dart`: a conditional import. It uses
  `window_manager` on desktop and is a no-op on the web.
  `window_manager` is pinned to `^0.5.2`, because 0.6 is a breaking rewrite.
- `macos/Runner/AppDelegate.swift`: a regular app with a Dock icon. It adds
  the "Game" main menu and the Dock menu (mode, card size, rules, restart),
  which talk to Dart over the channel.
- `web/`: the PWA. It has the manifest, a splash in `index.html` and its own
  service worker `pwa_sw.js` (network-first, offline fallback). Flutter's own
  service worker is a no-op stub.

## Release / deploy

- Every push to `main` runs `.github/workflows/pages.yml` (analyze, test,
  build web, deploy to GitHub Pages at https://oliverbyte.github.io/pocket-rail/).
- macOS releases are built locally. Zip the app with
  `ditto -c -k --sequesterRsrc --keepParent "build/macos/Build/Products/Release/Pocket Rail.app" Pocket-Rail-macOS.zip`
  and upload it with `gh release`. The app is ad-hoc signed and not
  notarized.

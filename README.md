# Orbit Hopper

**[Play it in your browser](https://harry0052.github.io/orbit-hopper/)**: on a computer it runs inside a phone frame (use the mouse as a finger); on a phone it opens full screen. No install, nothing to sign up for.


An original endless-arcade mobile game built with **Godot 4.7** and GDScript.

Circle a tiny planet, pick your moment, and launch along the tangent of your
orbit. Glide into the next world's gravity ring and you snap into a new orbit
with a chime of its own. Chain quick launches for a streak, dodge asteroids,
and fill a discovery book with ten kinds of world.

Portrait, one thumb, fully offline. No accounts, ads, analytics or purchases.

| Home | Practice | Flight | Preview | Results | Discoveries |
|---|---|---|---|---|---|
| ![Home](store/screenshots/01_home.png) | ![Practice](store/screenshots/02_practice.png) | ![Flight](store/screenshots/03_flight.png) | ![Preview](store/screenshots/04_preview.png) | ![Results](store/screenshots/06_results.png) | ![Discoveries](store/screenshots/07_discoveries.png) |

## Status

Release candidate for a first small launch. What that means precisely:

- **Verified here:** automated tests of the rules, the galaxy generator and the
  save data; an automated play-through that drives every screen with real touch
  events at four screen sizes; a 20-minute random-input soak; a fairness sweep
  of every pooled galaxy; and a debug Android build. Numbers and raw evidence
  are in [docs/TEST_REPORT.md](docs/TEST_REPORT.md).
- **Not verified here:** play on a physical phone or tablet, frame rate on real
  hardware, and how the sound actually sounds (it is synthesised by code and has
  not been listened to by a person). See [docs/MANUAL_TEST.md](docs/MANUAL_TEST.md)
  for the device checklist to run before publishing.
- **Needs you:** developer accounts, signing keys, a final bundle identifier and
  the store submission itself. See [docs/EXPORT.md](docs/EXPORT.md).

Known issues are listed, with priorities, in [docs/BUGS.md](docs/BUGS.md).

## How to play

| Input | Action |
|---|---|
| Tap | Launch along the tangent of your orbit, right now |
| Hold, then let go | Hold shows where a launch would fly; letting go launches |

- You fly in a straight line. Enter another planet's **gravity ring** (the
  dashed circle) and you are captured into its orbit, turning the way you came in.
- While you hold, a **dotted line** shows the flight and what waits at its end:
  a tick for a new planet, a hollow dot for one you have visited, a cross for
  an asteroid, a question mark for empty space. The **gold arc** on your orbit
  is the stretch you can launch from.
- Every *new* planet is a **hop**. Launch within one lap of arriving and the
  hop extends your **streak**, which multiplies hop score (up to x8). A quick
  tap without the preview adds an **instinct** bonus.
- Miss everything and the **rescue jets** bring you back for one fuel cell.
  With an empty tank a miss ends the run. Asteroids end it at once.
- **Ring planets** refill one fuel cell the first time you reach them.
- The first visit to each of the ten kinds of world goes into the discovery
  book and pays bonus stardust. Stardust opens a second star map, astronaut
  suits and ship trails.

## Run it

1. Install [Godot 4.7.x](https://godotengine.org/download) (standard build).
2. Open `project.godot` in the editor and press Play, or from a terminal:

```bash
godot --path .
```

On a desktop the mouse acts as a finger.

## Tests

```bash
godot --headless --path . --import
```

```bash
godot --headless --path . --script res://tests/run_tests.gd
```

The second command exits non-zero if any test fails. Run a subset with
`-- --only=<text>`, for example `-- --only=test_orbit`.

The automated play-through needs a display (use `xvfb-run` on a headless box):

```bash
tools/run_bot.sh bot_smoke.gd /tmp/orbit-shots 390x844
```

It writes screenshots and a `report.json` to the output folder and exits
non-zero on any failure or engine error. `tools/collect_evidence.sh` runs
everything and refreshes `docs/evidence/`.

## Project layout

```text
main.tscn               boot scene
scenes/                 home, game, results, hangar, book (thin wrappers around scripts/ui)
scripts/core/           boot, palette, content loading, progression rules
scripts/game/           simulation, galaxy generator, auto-player (no rendering code)
scripts/ui/             screens, HUD and all drawing code
kit/                    shared foundation: save file, audio, screen flow, widgets, test tools
data/                   tuning.json, planets.json (kinds, star maps, practice route), catalog.json
assets/                 font (OFL), synthesised audio, icons
tests/                  headless tests and play-test bot scenarios
tools/                  content and asset tools (audio, icons, galaxy report, evidence)
docs/                   test report, device test plan, export steps, store listing, bugs
```

How the blueprint's subsystems map to code:

| Subsystem | Where |
|---|---|
| PlanetOrbit | `OrbitSim._step_orbit` (angle plus an elastic radius spring) |
| TangentLaunch | `OrbitSim.launch`, `GalaxyGen.tangent_at` |
| CaptureZone | `OrbitSim._capture` (once per arrival; scores once per planet) |
| TrajectoryPreview | `OrbitSim.preview`, `launch_arcs`, drawn by `GalaxyView` |
| PlanetGenerator | `GalaxyGen` (seeded; checks a launch window for every hop as it builds) |
| DiscoveryBook | `OrbitSim.known_kinds` / `new_kinds`, persisted by `Progress` |
| RunScore | `OrbitSim._score_capture` |

Game rules never touch nodes: `scripts/game/orbit_sim.gd` is a fixed-step
simulation that the screens only read from. Flights are straight lines solved
exactly by one routine, `GalaxyGen.cast`, which the generator, the preview and
the simulation all share, so the preview cannot disagree with the flight.

## Tuning and content

- All balance numbers live in `data/tuning.json`.
- Planet kinds, the two star maps and the fixed six-planet practice route are
  in `data/planets.json`.
- After changing either file, re-check fairness:

```bash
godot --headless --path . --script res://tests/run_tests.gd -- --only=test_galaxy
```

```bash
godot --headless --path . --script res://tools/galaxy_report.gd
```

  The second command checks every hop of every pooled galaxy from both orbit
  directions, flies them with the reference auto-player and rewrites
  `docs/galaxy_report.txt`.
- Sound is rendered by `tools/make_audio.py` (needs `numpy`, `scipy`,
  `soundfile`); each planet kind gets its own capture chime. Icons are
  rasterised from `icon.svg` by `tools/make_icons.gd`.

## Browser preview

The playable page linked at the top is the game's real web export (Godot,
single-threaded, so it runs on plain static hosting) inside a phone-frame page.
It lives on the `gh-pages` branch and is served by GitHub Pages. To rebuild it:

```bash
tools/make_web_preview.sh /tmp/preview
```

Then commit the contents of that folder to `gh-pages`. Progress in the browser
is saved in the browser's own storage.

## Credits and licences

Game design, code, art and audio in this repository are original to this
project. See [LICENSE.md](LICENSE.md) for terms and third-party notices
(Godot Engine, and the Space Grotesk font under the SIL Open Font License). The
design brief this was built from is kept as [GAME_BLUEPRINT.md](GAME_BLUEPRINT.md).

# Known issues and open risks

Priorities: **P0** blocks release, **P1** should be resolved before a public
launch, **P2** is polish. Nothing here is hidden behind a passing test.

## P0

None known.

## P1

| # | Issue | Why it matters | What to do |
|---|---|---|---|
| 1 | Never run on a physical phone or tablet. | Touch feel, frame rate, notch handling, vibration and battery use are unverified. Everything was tested with scripted touches on a software renderer. | Run `docs/MANUAL_TEST.md` on real devices. |
| 2 | Audio has not been listened to by a person. | All sounds, the ten planet chimes and the music loop are synthesised by code and checked only numerically (levels, length, loop seam). They may sound harsh, dull or repetitive. | Listen on a phone speaker and headphones; tune `tools/make_audio.py` or replace files in `assets/audio`. |
| 3 | Bundle identifier is a placeholder (`com.harry0052.orbithopper`). | It cannot be changed after the first store upload. | Decide the final id before uploading. |
| 4 | Only a debug-signed APK was built. | Store builds need a release keystore (Android App Bundle) and a Mac with Xcode (iOS). | Follow `docs/EXPORT.md`. |
| 5 | Timing difficulty has only been played by scripts. | Every hop has a launch window of at least 150 ms from either orbit direction, which proves hops are reachable, not that the timing feels right to a person. | Watch new players; tune `lap_seconds`, `capture_extra` and `min_window_ticks` in `data/tuning.json`. |

## P2

| # | Issue | Notes |
|---|---|---|
| 6 | "Larger text" applies from the next screen, not instantly. | A toast says so. |
| 7 | Shape edges are not anti-aliased (the Compatibility renderer has no 2D MSAA). | Invisible on high-density phone screens; slightly visible on low-density tablets. |
| 8 | One music loop for the whole game. | A second loop for menus would add variety. |
| 9 | English only. | All text is in code; no localisation tables yet. |
| 10 | Gravity does not bend the flight path. | By design: flights are straight lines and capture happens at the gravity ring (the blueprint excludes N-body simulation). The "elastic snap" is the orbit radius springing into place after capture. |
| 11 | A resumed run starts in a settled orbit round the last planet reached, with the streak reset. | By design (a checkpoint is taken at each new planet). Score, hops, fuel, stardust and discoveries carry over. |
| 12 | The debug APK manifest lists `android.permission.DUMP` (from Godot's debug template). | Confirm it is absent from the release build's manifest before upload. |
| 13 | Safe-area insets were only exercised with simulated values. | Real cut-out shapes should be checked on a notched device. |
| 14 | The two star maps share the same ten kinds of world. | Lavender Reach changes the pacing (rarer kinds sooner, quicker orbits, more asteroids) and the colours, not the cast. |
| 15 | Asteroids do not move. | "Basic asteroid" per the blueprint; moving rocks would need the preview to show time as well as place. |
| 16 | The menu background (a live galaxy) is frozen when Reduce motion is on. | Intentional. |

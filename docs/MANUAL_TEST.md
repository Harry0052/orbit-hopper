# Manual test plan (physical devices)

Automated tests cover the rules, the save file and a scripted play-through.
They cannot judge feel, frame rate, sound or real fingers. Run this list on
real hardware before publishing. Mark each line PASS / FAIL and note the
device.

Suggested devices: one small Android phone (about 5.5", mid-range), one recent
iPhone with a notch or Dynamic Island, and one tablet if you intend to support
tablets.

## Install and first launch

- [ ] Fresh install starts with no network connection and reaches the home screen.
- [ ] Nothing important sits under the notch, status bar or home indicator.
- [ ] PLAY starts practice; the card disappears after about 3 seconds or on tap.
- [ ] The six-planet practice route can be completed without being told what to do (watch a new player, do not coach).
- [ ] A miss during practice is rescued for free and explained once.

## Core feel

- [ ] A tap launches with no noticeable delay, along the direction the nose marker shows.
- [ ] Holding shows the dotted flight path within a fraction of a second; letting go launches.
- [ ] The flight ends exactly where the preview said (capture, asteroid or miss).
- [ ] The gold launch arc is easy to see and wide enough to hit with a thumb.
- [ ] Capture feels like a snap: the orbit springs in, the planet squashes, its own chime plays.
- [ ] A second tap during a flight does nothing. A finger still down when you arrive does not launch on release.
- [ ] Asteroids are clearly dangerous at a glance; a hit ends the run at the rock's visible edge.
- [ ] The streak ring in the corner makes it clear how long you have to launch.
- [ ] Play 10 runs: every game over has an obvious cause shown on the result screen.
- [ ] Frame rate looks smooth for a 5-minute run (no hitch when a new planet appears).

## Interruptions

- [ ] Phone call / notification shade during a run: the game is paused when you return.
- [ ] Press the home button mid-run, reopen: the pause menu is showing; Resume continues from the same point in the orbit.
- [ ] Force-close mid-run, reopen: home offers CONTINUE RUN from the last planet reached.
- [ ] Android back button: pauses during play, closes dialogs, leaves the app from home.
- [ ] Rotate the device: the game stays in portrait.

## Settings

- [ ] Music and sound sliders change volume independently; both at zero is silent.
- [ ] Vibration off stops all vibration.
- [ ] Reduce motion removes the screen flash, shake and confetti and freezes the menu background; the game is still fully playable.
- [ ] Larger text applies on the next screen and nothing is clipped.
- [ ] How to play restarts practice.
- [ ] Reset progress asks first, then clears scores, unlocks and the discovery book but keeps settings.
- [ ] Privacy and Credits & licences open and scroll.

## Progress

- [ ] End a run: stardust shown on the result screen matches the total on home.
- [ ] Open something in the hangar: stardust falls by exactly its cost; it is selected and visible in play.
- [ ] A locked item explains how much more stardust is needed.
- [ ] A newly met kind of world appears in the discovery book with a visit count; unknown kinds stay hidden.
- [ ] Selecting the second star map changes the look and pace of the next run.
- [ ] Close and reopen the app: best score, stardust, unlocks, discoveries and settings are all still there.

## Sound (not yet reviewed by ear)

- [ ] Music loops without a gap or click.
- [ ] The ten capture chimes sound distinct but belong together.
- [ ] No effect is harsh, too loud relative to the others, or annoying after 5 minutes.
- [ ] Sound stops when the app goes to the background.

## Soak

- [ ] Play for 20 minutes including many quick retries: no crash, no slowdown, no stuck screen.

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
- [ ] Nothing important sits under the notch, status bar or home indicator; the BOOST button clears the home indicator.
- [ ] PLAY starts the first dig; the card disappears after about 3 seconds or on tap.
- [ ] The first dig can be finished without being told what to do: steering round the bedrock, the fuel can, BOOST through the hard rock, the fossil (watch a new player, do not coach).
- [ ] Nothing in the first dig can end it.

## Core feel

- [ ] Dragging moves the target marker at once, wherever on the screen the thumb rests; a finger that only rests changes nothing.
- [ ] The drill follows a dragged thumb closely enough to weave between bedrock blocks.
- [ ] Letting go sends the drill straight down, and that is easy to predict.
- [ ] BOOST is easy to reach while the other thumb steers; both work at the same time with no missed presses.
- [ ] The three rock strengths are told apart at a glance, and hard rock clearly slows and heats the drill.
- [ ] Bedrock reads as "cannot dig", lava as "keep away", hot rock as "costs heat" - before touching them.
- [ ] The four gems can be told apart by shape, also in bright light.
- [ ] The heat and fuel gauges are understood without explanation; their warnings come early enough to act on.
- [ ] Seams (dotted lines) are recognised as the place to refuel.
- [ ] Breaking into brittle rock feels good: the seam shatters, the fossil is revealed, sound and vibration land together.
- [ ] Play 10 digs: every ending has an obvious cause shown on the result screen.
- [ ] The thumb does not hide what matters (tiles just below the drill).
- [ ] Frame rate looks smooth for a 5-minute dig, including big cascades.

## Interruptions

- [ ] Phone call / notification shade during a dig: the game is paused when you return, and no fuel was used.
- [ ] Press the home button mid-dig, reopen: the pause menu is showing; Resume continues.
- [ ] Force-close mid-dig after passing a seam, reopen: home offers CONTINUE DIG from that seam.
- [ ] Force-close on the result screen, reopen: the ore and fossils of that dig are in the garage and the museum.
- [ ] Android back button: pauses during play, closes dialogs, leaves the app from home.
- [ ] Rotate the device: the game stays in portrait.

## Settings

- [ ] Music and sound sliders change volume independently; both at zero is silent.
- [ ] Vibration off stops all vibration.
- [ ] Reduce motion removes the screen flash and shake, stills lava and hot rock and freezes the menu background; the game is still fully playable.
- [ ] Larger text applies on the next screen and nothing is clipped.
- [ ] BOOST button on the left: the button moves, hints move out of its way, play is unchanged.
- [ ] How to play restarts the first dig.
- [ ] Reset progress asks first, then empties the garage, the museum and the bests but keeps settings.
- [ ] Privacy and Credits & licences open and scroll.

## Progress

- [ ] End a dig: the ore shown on the result screen matches the increase in the garage account.
- [ ] Buying an upgrade costs the price shown, once, and survives closing the app.
- [ ] A casual dig is visibly faster after the Drill Motor upgrade; a challenge dig is not.
- [ ] Challenge and casual keep separate best depths.
- [ ] A fossil found on a dig is in the museum afterwards; the first one stands on the centre plinth.
- [ ] A backdrop opens when the museum has enough fossils and can then be hung; locked ones say what is missing.
- [ ] Close and reopen the app: ore, upgrades, museum, bests and settings are all still there.

## Sound (not yet reviewed by ear)

- [ ] Music loops without a gap or click.
- [ ] The dig sound is pleasant at several tiles a second; hard rock sounds harder.
- [ ] No effect is harsh, too loud relative to the others, or annoying after 5 minutes.
- [ ] Sound stops when the app goes to the background.

## Soak

- [ ] Play for 20 minutes including many quick retries: no crash, no slowdown, no stuck screen.

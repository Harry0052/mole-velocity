# Mole Velocity

**[Play it in your browser](https://harry0052.github.io/mole-velocity/)**: on a computer it runs inside a phone frame (use the mouse as a finger); on a phone it opens full screen. No install, nothing to sign up for.


An original endless-arcade mobile game built with **Godot 4.7** and GDScript.

A mole, a drill and a very deep hole. The drill digs down by itself; you drag
to steer it through layered earth, round bedrock and away from lava, grabbing
gems and fuel on the way. Hard rock heats the drill, the tank runs down, and a
tap on BOOST punches through - at a price. Bring your finds back to the garage
and the fossil museum.

Portrait, fully offline. No accounts, ads, analytics or purchases.

| Home | First dig | Breakthrough | Clay beds | Deep basalt | Results | Garage | Museum |
|---|---|---|---|---|---|---|---|
| ![Home](store/screenshots/01_home.png) | ![First dig](store/screenshots/02_first_dig.png) | ![Breakthrough](store/screenshots/03_breakthrough.png) | ![Clay beds](store/screenshots/04_clay_beds.png) | ![Deep basalt](store/screenshots/05_deep_basalt.png) | ![Results](store/screenshots/06_results.png) | ![Garage](store/screenshots/07_garage.png) | ![Museum](store/screenshots/08_museum.png) |

## Status

Release candidate for a first small launch. What that means precisely:

- **Verified here:** automated tests of the drill rules, the shaft generator
  and the save data; an automated play-through that drives every screen with
  real multi-touch input at four screen sizes; a 20-minute random-input soak; a
  sweep that digs every pooled shaft; and a debug Android build. Numbers and
  raw evidence are in [docs/TEST_REPORT.md](docs/TEST_REPORT.md).
- **Not verified here:** play on a physical phone or tablet (how steering by
  drag feels under a real thumb), frame rate on real hardware, and how the
  sound actually sounds (it is synthesised by code and has not been listened to
  by a person). See [docs/MANUAL_TEST.md](docs/MANUAL_TEST.md) for the device
  checklist to run before publishing.
- **Needs you:** developer accounts, signing keys, a final bundle identifier and
  the store submission itself. See [docs/EXPORT.md](docs/EXPORT.md).

Known issues are listed, with priorities, in [docs/BUGS.md](docs/BUGS.md).

## How to play

| Input | Action |
|---|---|
| Drag anywhere | Steer: the target marker moves sideways as far as your finger does; the drill digs across to it, then carries on down |
| Let go | Straight down |
| Tap BOOST (bottom right; Settings can move it to the left) | A short burst of speed for 10 fuel |
| Keyboard (desktop, web) | Left / right or A / D to steer, space to boost |

- The shaft is 20 tiles wide and endless. **Soft** earth is quick, **medium**
  takes twice as long, **hard** rock twice as long again - and heats the drill.
- **Bedrock** (hatched) cannot be drilled: steer round it. **Lava** cannot be
  drilled either and heats the drill while it is next to it. **Hot rock**
  (glowing cracks) can be drilled but gives a jolt of heat.
- **Heat** falls again in soft earth. At 100 the drill overheats and the dig ends.
- **Fuel** drains with time. Every 30 m a dotted **seam** of soft earth crosses
  the whole shaft with two fuel cans on it, one in each half. Run dry and the
  dig ends.
- **BOOST** more than doubles the pace for a moment, halves what hard rock asks
  and halves the heat it makes.
- **Brittle rock** (pale, cracked) shatters as a whole seam when the drill
  breaks into it - and what was inside is yours: often a **fossil**.
- Score = depth + gems + fossils. Standing still or digging sideways scores
  nothing. Gems become **ore** for the garage; fossils and gem samples go to
  the **museum**.
- Two ways to dig: **Casual** uses your garage upgrades in a new shaft every
  time; **Challenge** is the stock drill in the same shaft every time, with its
  own best depth.
- The very first dig is practice: bedrock to steer round, a fuel can, hard rock
  to boost through and a fossil behind it. It cannot be lost.

## Run it

1. Install [Godot 4.7.x](https://godotengine.org/download) (standard build).
2. Open `project.godot` in the editor and press Play, or from a terminal:

```bash
godot --path .
```

On a desktop use the keyboard; the mouse acts as a single finger.

## Tests

```bash
godot --headless --path . --import
```

```bash
godot --headless --path . --script res://tests/run_tests.gd
```

The second command exits non-zero if any test fails. Run a subset with
`-- --only=<text>`, for example `-- --only=test_drill`.

The automated play-through needs a display (use `xvfb-run` on a headless box):

```bash
tools/run_bot.sh bot_smoke.gd /tmp/mole-shots 390x844
```

It writes screenshots and a `report.json` to the output folder and exits
non-zero on any failure or engine error. `tools/collect_evidence.sh` runs
everything and refreshes `docs/evidence/`; `tools/make_test_report.py` then
rebuilds `docs/TEST_REPORT.md` from it.

## Project layout

```text
main.tscn               boot scene
scenes/                 home, game, results, garage, museum (thin wrappers around scripts/ui)
scripts/core/           boot, palette, content loading, progression rules
scripts/game/           drill simulation, tile grid, shaft generator, reference driller (no rendering code)
scripts/ui/             screens, HUD, boost button and all drawing code
kit/                    shared foundation: save file, audio, screen flow, widgets, test tools
data/                   tuning.json, catalog.json (gems, fossils, backdrops), tutorial.json (the authored first dig)
assets/                 font (OFL), synthesised audio, icons
tests/                  headless tests and play-test bot scenarios
tools/                  content and asset tools (audio, icons, shaft sweep, evidence, report)
docs/                   test report, device test plan, export steps, store listing, bugs
```

How the blueprint's subsystems map to code:

| Subsystem | Where |
|---|---|
| TileGrid | `TileGrid` (a rolling window of rows; `take()` hands a tile's contents out exactly once) |
| DrillMotor | `DrillSim._choose_move`, `_drill` (automatic descent, steering, boost; it can only enter tiles it has drilled) |
| BreakResolver | `DrillSim._destroy`, `_process_cascade` (brittle seams fracture tile by tile; nothing pays twice) |
| HeatFuel | the fuel and heat lines of `DrillSim.step`, `_check_heat`, and the clamped refill in `_award` |
| DepthGenerator | `DepthGenerator` (seeded chunks with a fuel seam, an easy vein and no dead ends) |
| PickupManager | `DrillSim._award` (gems, fuel cans, fossils) |
| MuseumSave | `Progress` (ore, upgrades, the two modes, museum collection and decoration, saved after every dig) |

Game rules never touch nodes: `scripts/game/drill_sim.gd` is a fixed-step
simulation that the screens only read from. That is what makes the rules
testable without a display and identical at 30, 60 or 144 fps.

## Tuning and content

- All balance numbers live in `data/tuning.json`, including the three geology
  bands (how much medium, hard, bedrock, hot rock and lava; which gems; which
  fossil).
- The first dig is drawn as rows of characters in `data/tutorial.json`.
- After changing either file, re-check that every shaft can still be dug and
  that fuel is always within reach:

```bash
godot --headless --path . --script res://tests/run_tests.gd -- --only=test_shaft
```

```bash
godot --headless --path . --script res://tools/shaft_report.gd
```

  The second command checks every seam of every pooled shaft, digs each shaft
  for 600 m with the reference driller and rewrites `docs/shaft_report.txt`.
- Sound is rendered by `tools/make_audio.py` (needs `numpy`, `scipy`,
  `soundfile`). Icons are rasterised from `icon.svg` by `tools/make_icons.gd`.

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
(Godot Engine, and the Baloo 2 font under the SIL Open Font License). The
design brief this was built from is kept as [GAME_BLUEPRINT.md](GAME_BLUEPRINT.md).

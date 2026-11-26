# Known issues and open risks

Priorities: **P0** blocks release, **P1** should be resolved before a public
launch, **P2** is polish. Nothing here is hidden behind a passing test.

## P0

None known.

## P1

| # | Issue | Why it matters | What to do |
|---|---|---|---|
| 1 | Never run on a physical phone or tablet. | Steering by drag depends on feel: whether the drill follows the thumb fast enough, and whether the thumb hides what is coming. Everything was tested with scripted touches on a software renderer. | Run `docs/MANUAL_TEST.md` on real devices. |
| 2 | Audio has not been listened to by a person. | All sounds and the music loop are synthesised by code and checked only numerically (levels, length, loop seam). The dig sound plays several times a second and must not grate. | Listen on a phone speaker and headphones; tune `tools/make_audio.py` or replace files in `assets/audio`. |
| 3 | Bundle identifier is a placeholder (`com.harry0052.molevelocity`). | It cannot be changed after the first store upload. | Decide the final id before uploading. |
| 4 | Only a debug-signed APK was built. | Store builds need a release keystore (Android App Bundle) and a Mac with Xcode (iOS). | Follow `docs/EXPORT.md`. |
| 5 | Difficulty and prices have only been played by scripts. | The reference driller never runs short of fuel or gets close to overheating, which proves every shaft is fair, not that the pace suits people. Upgrade prices are first guesses. | Watch new players; tune `data/tuning.json`. |

## P2

| # | Issue | Notes |
|---|---|---|
| 6 | "Larger text" applies from the next screen, not instantly. | A toast says so. |
| 7 | Shape edges are not anti-aliased (the Compatibility renderer has no 2D MSAA). | Fits the pixel-clean look; slightly visible on low-density tablets. |
| 8 | One music loop for the whole game. | A second loop for the deep basalt would add variety. |
| 9 | English only. | All text is in code; no localisation tables yet. |
| 10 | The drill moves a whole tile at a time. | By design: it is what guarantees the drill can never overlap bedrock. Steering therefore answers at the next tile, at most about half a second later in hard rock. |
| 11 | On a phone about eleven of the shaft's twenty columns are in view; the camera follows the drill sideways. | So that tiles and gems stay large enough to read. Tablets see more columns. Steering is therefore by drag distance (the target moves as far as the finger does), not by touching a spot. |
| 12 | A dig can only be resumed from the last seam it passed (every 30 m), with at least 60% fuel and a cool drill. | By design. Ore and fossils found before that seam are kept; what was found after it is banked only if the dig is finished or a new one is started. The seam's fuel cans are there again after a resume. |
| 13 | The BOOST button and tutorial hints sit over the bottom of the shaft. | They cover tiles the drill will reach a few seconds later; the hints are short-lived. |
| 14 | Geology below 160 m does not change any more. | Three bands are the launch content the blueprint asks for; the deep basalt goes on for ever at the same difficulty. |
| 15 | The challenge is one fixed shaft, compared only with your own best. | There is no online leaderboard (the game is offline by design). |
| 16 | Museum decoration is small: three backdrops and the choice of centre piece. | "One tiny museum display" is the launch scope. |
| 17 | The debug APK manifest lists `android.permission.DUMP` (from Godot's debug template). | Confirm it is absent from the release build's manifest before upload. |
| 18 | Safe-area insets were only exercised with simulated values. | Real cut-out shapes should be checked on a notched device. |
| 19 | The menu background (a live dig) is frozen when Reduce motion is on. | Intentional. |

# Reproduce the Burns Play comparison

1. Start the production sandbox in a fresh profile with the default Spire. Choose Fly, press Z and Enter, advance the paused flight exactly two seconds with `deck.advance(2.0)`, wait for completion and press X. Save with Ctrl+S. The flight is on stage 1 at T+2 with no scheduled burn.
2. Restore with Ctrl+O and press N to open Burns. Press and hold the left button over Play. Tap Escape while holding. Read `Play.pressed`, the deck rate and the flight clock immediately. Keep holding for one second, release, then observe for another 1.25 seconds.
3. Restore the same checkpoint with Ctrl+O and press N. Press and hold Play, then release over the visible button. Observe for 2.25 seconds. Count Play signals separately for each trial.

The 18-second silent recording shows the base first and the paired build at 9 seconds. Both halves use scripted viewport input and a gold pointer ring while held. The display labels use the recorded signal counts and rate samples. The recording adds bands outside the original 1280 × 800 frame.

The replay uses Godot 4.7.2 stable official ed1daf0bf with a fixed 24 frames per second. It loads `res://client/sandbox/main.tscn` and sends events through the root viewport. The centre of Play was (83.5, 755). Within each half, press on frame 29, tap Escape on 54, release on 78, restore on 108, reopen on 110, press on 142 and release on 162. Measurements on 108 and 216 precede restore and recording end respectively. The longer hold after Escape makes the order visible. The PR test waits one process frame. This separate replay covers intentional Play release and the Escape case only.


## Revisions

Before uses [eb78904a](https://github.com/NightTrek/open-space-program/commit/eb78904a5bc9ad5b657c83af4c30cca1aea27ce2). After uses [a3b264a5](https://github.com/NightTrek/open-space-program/commit/a3b264a5e834358185cd204d55f15db6621120b0), the merge of [84de5327](https://github.com/NightTrek/open-space-program/commit/84de5327e8031327784bd7f92c0508bd1c0f0281). The recording checkouts matched their Git trees. The controls compare sampled outcomes. Individual intermediate frames can differ slightly.

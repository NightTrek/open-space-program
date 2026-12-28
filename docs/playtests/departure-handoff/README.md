# Does a held W cancel Guide?

Look at the lower right of **Orbital departure** while W is still down. On the [parent of #325](https://github.com/NightTrek/open-space-program/commit/d8724705fde6c453e014b061ccbb452a1195576a), the pilot had already dropped to **Manual**. On the [merged build](https://github.com/NightTrek/open-space-program/commit/1de38927f9cefb1f6fbcf179c4ed3044e80f10c3), it stayed in **Vertical departure** through the release. A new press after the game processed that release took manual control.

| Moment in the delayed run | Parent | Merged |
| --- | --- | --- |
| Open H on the pad | [Manual](ready.png) | [Manual](ready.png) |
| Hold W and click Guide once | [Manual](manual.png) | [Vertical departure](guided.png) |
| Release W and let the screen draw | [Manual](manual.png) | [Vertical departure](guided.png) |
| Tap W again | [Manual](manual.png) | [Manual](manual.png) |

| Parent while W is down | Merged while W is down |
| --- | --- |
| ![Manual with Guide available again](manual.png) | ![Vertical departure with Manual control available](guided.png) |

The images are untouched 1280 × 800 game viewport captures. Eight samples produced three distinct PNGs. Identical files share a link. The [trace](events.csv) lists the SHA-256 of each captured frame. A repeated image can hide a change in pitch.

## Reproduce the handoff

1. Fly a fresh Spire, leave it paused on Vela and press **H**. Keep the default 150 km target and 90° bearing. Leave the fields unfocused.
2. Hold **W**. While holding it, click **Guide to orbit** once. Keep holding past the first keyboard repeat. Read the pilot status before releasing W.
3. Release W. Once that release has reached the game, tap W again. Check for **Manual** and pitch zero after the tap. A final image alone misses the original fault.

The paired runs used Godot 4.7.2 stable on Linux with a private X11 display. A test fixture opened the scene and H page. XTest sent the W edges and the left click at (1019, 308). This exercised the native input path with synthetic input. No hardware keyboard, window switch, save, restore or flight time advance was involved.

For `delayed` the driver set X11 repeat to 660 ms at 25 Hz, sent W down, waited 40 ms and clicked. It held game dispatch for about 1.4 s from the start of that batch and disabled repeat before resuming. It sampled the first hold and the first release separately, then waited 60 ms in the next batch before a 50 ms tap. Scheduling varied. The parent received 10 echoes and the merge received 12. Each received 19 ordinary duplicate downs between the click and the first release.

An `input` row records state **before** Godot routes an event. A `draw` row samples the rendered result. The frame number counts engine frames. Simulation tick, stage and rate remained zero. In both delayed runs step 4 sees an active pilot at the first duplicate. Step 5 already shows manual on the parent. Check the first W release too, at steps 34 and 36 respectively.

## A second press can still be missed

With repeat disabled for the whole trial, both builds showed the same difference.

| Trial | Delivery of first release and new tap | W events reported by Godot | Final owner |
| --- | --- | --- | --- |
| `split` | Draw after release, then tap | release → down → release | Manual |
| `batched` | One batch with a 60 ms gap | release → echo → release | Guide |
| `long_gap` | One batch with a 300 ms gap | release → echo → release | Guide |

Two earlier seven-scene runs on the merge each passed six behavioral checks. Both failed the delayed hold followed by a fresh tap. The tap came through as an echo in the same frame as the first release. The controlled trials above separate this failure from the pre-release duplicates in [#317](https://github.com/NightTrek/open-space-program/issues/317). These timings describe the test inputs and establish no threshold for players.

The [game regression](../../../tests/sandbox/departure_repeat.gd) exercises viewport events. Run it with and without `--rendered` on a machine with a display. The X11 batching experiment is separate.

```sh
python3 -B tools/check.py --suite departure_repeat --rendered --phase-timeout 0 --jobs 1
```

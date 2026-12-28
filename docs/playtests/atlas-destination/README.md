# Find Orra beside the correction

The amber ring marks the spacecraft at the selected time. Just below it, two short brackets mark Orra. At **+74.75 d**, try clicking the two names in turn.

![Fitted interplanetary route with the Orra label left of the planet and the Correct label to the right of the ring.](after_correct.png)

| Fitted Atlas at 1280 × 800 | Original | Revised |
| --- | --- | --- |
| Depart at Vela | [Orra named](depart.png) | Same pixels |
| Correct course | [Brackets alone](before_correct.png) | [Clickable name](after_correct.png) |
| Capture at Orra | [Orra named](capture.png) | Same pixels |

## Replay

1. Roll out **Spire** on **Vela**. Press **F3** and then **H**. Leave the departure at **150 km** and **90°**. Click **Guide to orbit** and check that the range is paused.
2. Enter `420` beside Play and click **Advance s** once. Wait for **Orbit established** at **00:07:00**. Close Departure with Escape.
3. Click **Map → Open atlas → Transfer**. Set **Target** to **Orra**. Keep capture altitude at **120 km** and earliest delay at **0 s**. Click **Find transfer window**. Leave the view fitted.
4. Click **Depart** on the plot, then **Correct**. Look for the ring near (542, 554) and the bracketed planet near (547, 574). Click **Orra** to open **Target**. Check that the camera, pin and live flight stay put. Choose **Transfer**, then click **Capture**.

An ordinary label keeps its position. If the selected world has no room, the plot tries a longer line after placing the other names. A crowded view may still show the marker alone. The event list and ruler remain available.

## Verify the change

Use Godot 4.7.2. For the original run, add only [the test](../../../tests/astrodynamics/atlas_destination.gd) and [its registration](../../../tests/suites/astrodynamics/atlas_destination.json) to `b8e764f0b58613eb7fc1bbdde806063ea91d29bb`.

```sh
python3 -B tools/check.py --suite atlas_destination --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite atlas_destination --phase-timeout 0 --jobs 1 --rendered
```

| Run | Headless | Rendered |
| --- | ---: | ---: |
| Original | 46/48 | 60/63 |
| Revised | 48/48 | 63/63 |

The automated replay sends Guide and Pause in one input batch at tick zero. It checks the clock, control owner, workshop, schedule, transfer estimate, camera and selected time at each stop. The first failure on the original is `ATLAS_DAY.destination.correct.name`. Target selection also fails. The rendered test additionally checks for bright lettering in both halves of the label.

All four pictures are unmodified Godot captures. Both runs produced identical PNGs at Depart and Capture, so each is stored once. The Correct pair differs at 1,231 pixels inside x 436–544 and y 506–571. The longer line crosses the coast and plan traces. The names, markers and trajectory remain distinct.

M50-106 · [#320](https://github.com/NightTrek/open-space-program/issues/320) · AI-assisted by Rowan Vale (Codex).

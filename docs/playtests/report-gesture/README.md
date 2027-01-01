# Leave a report without moving the camera

[M50-164 · #462](https://github.com/NightTrek/open-space-program/issues/462) · Godot 4.7.2 · 1280 × 800

The camera used to follow the pointer after a mouse release inside Flight history. The report had received the release while the camera was still waiting for it. Opening a report now ends the gesture in the exterior and standard chart. A new drag still works.

## Try it on the pad

1. Roll out Spire. Leave the clock paused in Chase. Measure coordinates from the top left of the game window.
2. Wheel down one notch at (612, 302). Hold the left button and drag to (640, 310).
3. Keep holding. Tab to **01 Spire** in the flight strip, then press Enter. In this run focus visited Assembly, Pause, 1×, 5×, 25× and 01 Spire.
4. Release inside the right pane of **Flight history**. Press Escape. Move to (663, 314), then (783, 232), without pressing a button. Watch the horizon and rocket.
5. Make a new left drag to (711, 253), release and move again. The camera should turn only during the new drag.

| Release here | A new drag after closing |
| --- | --- |
| ![Flight history with Spire selected and the launch record on the right](report.png) | ![A deliberate drag changes the Chase view while the clock stays at zero](fresh.png) |

| Before, after moving with no buttons held | Fixed, after the same motion |
| --- | --- |
| ![The camera has tilted down toward the pad](before.png) | ![The horizon stays in the same position it had before opening Flight history](after.png) |

Both versions showed identical frames immediately after Escape. The first free movement shifted a projected part centre by 0.837 px on the old build. The longer sweep made the difference clear. On the fixed build the frames after Escape and both movements were byte-identical. The next deliberate drag moved a projected centre by 6.424 px.

## Repeat after restoring a flight

Use a disposable save. Roll out Spire, press F3 and use **Save all**, then **Restore**. Open **Sensors** and press Escape to return focus to its button. Wheel down at (612, 378). Right-drag to (640, 386), hold and press Enter. Release inside **Hardware instruments**. Select **#2 Veil 400** and check the heading. Return the pointer to (640, 386) inside the report. Press Escape, then move through (663, 390) to (783, 308) with both buttons up.

| The report still accepts a selection | After closing and moving the pointer |
| --- | --- |
| ![The selected second row and instrument heading both read Veil 400](sensors.png) | ![The restored flight remains on the pad with the detailed controls visible](restored.png) |

## Check the standard chart

Start a fresh Spire, press Z and Enter, open the detailed controls with F3 and advance two seconds. Press M. Pin the midpoint of the forecast. Open **Flights** during a pan, release inside the report and press Escape. Motion alone should leave both the pan and the pin unchanged. Also try keeping the button down through Escape during a scrub or a click on empty chart space. A late release must leave the pin intact. A deliberate new click on empty space clears it.

A separate rendered replay measured the movement from Escape through the longer sweep. Camera rows use the largest displacement of a projected part centre. The chart row uses the pan offset because the vehicle was outside the visible plot.

| Route | Before | Fixed |
| --- | ---: | ---: |
| Chase | 33.069 px | 0 px |
| Restored Sensors | 33.898 px | 0 px |
| Standard chart | +143 px right, 22 px up | 0 px |

All six images are unedited Godot viewport captures under X11. Coordinates and button states come from injected input. The clock, session snapshot and observed command signals stayed unchanged during each interrupted gesture. This replay also covers restore and a longer pointer sweep than the registered test.

## Repeat the regression

```sh
python3 -B tools/check.py --suite report_gesture --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite report_gesture --jobs 1 --phase-timeout 0 --rendered
```

With the new test and the three production files from [88a1584a](https://github.com/NightTrek/open-space-program/commit/88a1584ab2260808ccbb6d0a5f6b1098fed9f724), 58 of 64 checks passed in each mode. The first failure was `PROGRAM.report_gesture.chase.free`. Holding through Escape, Sensors, a blank click, scrubbing and panning accounted for the other five failures. With the fix all 64 passed in each mode. The expanded orbital view has its own gesture handling.

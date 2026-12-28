# Compare transfer choices from the keyboard

[Watch the 24-second keyboard comparison](Open-Orbit-Keys.mp4) ·
[English captions](Open-Orbit-Keys.srt) ·
[Four accessibility examples](grid-controls.json)

The first 12 seconds show [the earlier grid](https://github.com/NightTrek/open-space-program/tree/87aee258f6ff5029f443b26cdae6cf4eef69f2f8).
The second half repeats all 44 key presses on [the revised grid](https://github.com/NightTrek/open-space-program/tree/87e1c5b0005f43ea040b685f5dcb96be6791d414).
Watch the underline when the yellow focus outline moves. Then compare
where the second Tab from **Search grid** lands on Skein.

| Look for | Before | After |
| --- | --- | --- |
| Focus on the next cell while 2940 m/s stays selected | [5.42 s](atlas_route_focus_before.png) | [17.42 s](atlas_route_focus.png) |
| **Other path** switches the same cell to retrograde | 8.17 s | 20.17 s |
| Enter after four unavailable cells | [11.67 s, unchanged](atlas_route_sparse_before.png) | [23.67 s, fifth cell selected](atlas_route_sparse.png) |

## Try it in flight

Pause a flight in orbit around Vela. Open **Atlas**, choose **Orra**,
then open **Transfer → Compare**. Wait for the search to finish. Each
of the 35 cells can offer up to two paths.

1. Tab past **Refine grid** into the first available cell. Move with the
   arrow keys. The outline follows keyboard focus. The short bar under
   a number stays with the selected path.
2. Press **Enter** or **Space** to select the focused cell. Check the
   departure delay, transfer sense and cost against **Selected path**.
   For Orra the coast starts at escape from Vela. It ends on entry into
   Orra’s sphere. The climb out of Vela’s sphere takes additional time.
3. A dot means two paths are available. Select that cell first, then
   Tab to **Other path** and press **Enter** to switch directions.
   Press **Enter** again to return. An up arrow marks a cost above
   the stage budget. You can still inspect the path.
   Costs too wide for a cell use scientific notation in m/s. Hover
   over the cell or read its accessible name for the full cost.
4. Change a timing field. The previous choices should disappear. Run
   **Search grid** again. Tab skips dashes and unfinished estimates.

![Orra transfer grid. The bar marks 2940 m/s as selected in row two, column three. The focus outline is on 2373 m/s in the next column.](atlas_route_focus.png)

For a shorter trip, choose **Skein** and try **First coast** of 1 s.
The coast to Skein starts at departure. In this example the first four
cells have no valid encounter. Tab reaches the fifth cell, and Enter
selects it. The outline and bar now appear together.

To check small values, set **First departure** and **First coast**
to 0.001 s. Both axes should show 0.001. Read the first row across to
check that large costs stay inside their own buttons.

![Skein transfer grid with four unavailable cells followed by a focused, selected path. The right panel shows the shortfall and only one path in the cell.](atlas_route_sparse.png)

## Repeat the checks

The pictures show the unscaled 1280 × 724 Atlas area. The test flight
uses Dart at an orbital radius of 1,750,000 m and a capture altitude of
120 km. Other orbits can produce different times, costs and gaps.

Run from the project root with Godot 4.7.2. The second command needs
a display.

```sh
python3 -B tools/check.py --suite route_access --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite route_access --rendered --phase-timeout 0 --jobs 1
```

The test reads Godot’s accessible names and descriptions, sends keyboard
events and checks that the flight, clock and burn queue stay unchanged.
It compares the coast with the solved sphere crossing and the budget
with the actual cost. To try speech output, enable your screen reader
and repeat the steps above. Listen for the row, column, direction, cost,
selection state, timings, budget and any alternate path. Speech output
depends on the platform and reader settings.

## What was recorded

The clip uses the same Dart flight as the test. A script sends Tab,
arrow, Enter and Space events through Godot's viewport. The strip above
the 1280 × 724 game panel identifies the build, current task and last
key. Each half cuts from the completed Orra comparison to a completed
Skein search. The intervening setup and search wait are omitted. All
four linked game panels match the corresponding uncompressed frames
pixel for pixel. The clock, vehicle and maneuver queue stayed unchanged.

The [accessibility sample](grid-controls.json) comes from a separate
rendered run at those two revised screen states. The role, name and
description came from Linux AT-SPI. Godot supplied the zero-based cell
index, focus and enabled state. The system appends the button's short
visual text to its accessible name. Compare the first two entries to
see how selection can stay on one cell while focus moves to another.

The test used Godot 4.7.2, X11 and the AccessKit driver. It measured
the exported controls, without recording speech or testing a physical
controller. The video has an English subtitle track and no audio.

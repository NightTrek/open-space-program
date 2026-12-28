# Compare transfer choices from the keyboard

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

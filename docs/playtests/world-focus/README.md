# Keep focus when a world leaves the map

[M50-185 · #515](https://github.com/NightTrek/open-space-program/issues/515) · Godot 4.7.2 · Linux X11 · 1280 × 800

A long pan can take **Orra** off the screen. Watch the gold outline move to **Find ship**. Pressing Enter, Space or controller A should now bring your craft back to the middle of the map. The clock and the next stage should stay untouched.

## Try it from the pad

1. Fly the default Spire. Leave the clock paused and the throttle at zero. Press **M**.
2. Tab to **Help**, press Enter, then Tab from **Done** to **All worlds**. Press Enter. The button now offers **Vela system** for the trip back.
3. Move the pointer over empty sky on the left. Tab to **Orra**. The outline should surround the name.

![Both orbits fit on the map. A gold outline surrounds Orra.](orra.png)

4. Drag the sky to the right. A short pan moves Orra with its outline. If you release here, Enter should open its Transfer page in Atlas.
5. For the long pan, keep dragging until Orra leaves the right edge, then release. Look for the new outline on **Find ship** before pressing Enter.

| Before · no outline | After · Find ship selected |
| --- | --- |
| ![The panned map has no selected button](before.png) | ![A gold outline surrounds Find ship beneath the same panned sky](after.png) |

The pictures show the instant **before** confirmation. In the original game, an unguarded Enter fired Stage 0 at tick zero. Space started the clock. Each input in the replay uses a fresh flight.

## Keep the shortcuts

If you deliberately press Escape to leave the selection, panning should leave focus free. The same goes for opening the map controls with the pointer alone. In both cases Space should still start time. The replay stops it before the next clock update.

## Fit with Help closed

1. Return to **All worlds**, close **Help** and reach **Orra** with Tab. Leave the pointer over empty sky.
2. Double-click with the left button. Fit returns to the local chart and hides the planet buttons. **Find ship** should take focus immediately. Wait a moment and press Enter. The ship should move to the middle of the chart without firing a stage.
3. In a separate flight, guide Spire to a 150 km orbit, pause and advance 420 s. Repeat the sequence with the pointer over the middle of the forecast ruler. Double-click with the right button, then press Enter immediately. The chart should stay open. No Transfer page should appear.

A single click keeps the visible world selected. Fit and the mouse wheel now update the available Tab stops before the next input. The screenshots above illustrate the pan. The Fit cases check focus, the action that Enter fires, the clock and the full flight snapshot.

## Reproduce the check

```sh
python3 -B tools/check.py --suite world_focus --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite world_focus --jobs 1 --phase-timeout 0 --rendered
```

The replay drags from (260, 470) through (340, 470) to (860, 470). In the quick-release case the last motion and release arrive together, followed by a simulated A tap after layout. With the initial test and manifest from [54c96d46](https://github.com/NightTrek/open-space-program/tree/54c96d46c574adbef9f1461e54373cfdd3e3c111) alone on [the base](https://github.com/NightTrek/open-space-program/tree/661561e0c04faa918ac9a7532eaf4a9cca779705), the first failure is `PROGRAM.world_focus.enter.focus`. Headless went from 60/68 to 68/68. The rendered run went from 62/70 to 70/70, including the two native captures.

For the extended test, start from `54c96d46` with just the two updated test files. Both modes fail five checks, first `PROGRAM.world_focus.fit_plot.focus`. Enter fired Stage 0 after the plot refit. On the ruler it opened the old Orra selection. With the change in `client/sandbox/orbit_overview/view.gd`, the results went from 82/87 to 87/87 headless and 84/89 to 89/89 rendered. The two native captures match the previous revision byte for byte.

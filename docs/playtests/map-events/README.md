# Selecting a flight event

M50-79 · [#231](https://github.com/NightTrek/open-space-program/issues/231) · Godot 4.7.2 stable on Linux

Choose **AP** for the high point or **PE** for the low point. Hover or focus a label to read the full event name, time from now and centre altitude. Use a click, Enter or gamepad A to pin that instant. A gold label identifies the selection. On a vertical flight several events can have the same ground position. Pick the named label to distinguish them.

A pin inspects the current forecast. It does not advance the clock or order a burn. If flight continues, the chart keeps the delay from now while the orbit changes. The selected label applies only while the pin and that event have exactly the same time. Click empty space to clear the pin. Fit also resets the camera.

## Inspect the captures

| View | What to check |
|---|---|
| [Original enlarged plot](map_events_before.png) and [selectable markers](map_events_orbit.png) | The same orbit has a white ship inside a mint circle, narrow path, small direction arrows and short leaders. The scale stays visible. |
| [Keyboard selection](map_events_selected.png) | AP has the focus ring and the pin. The reading gives the full name, time and altitude. |
| [Vertical ascent](map_events_warnings.png) | Atmospheric exit and entry straddle the path. The crossing still shows its own countdown. |
| [Coincident ground positions](map_events_crowd.png) | All four labels remain selectable and the ship is visible inside the pin. |
| [Across the date line](map_events_track.png) | The short path wraps across the meridian and the selected ground crossing stays on the correct end. |

These are native 1280 × 593 plot captures from a 1280 × 800 viewport. The [test](../../../tests/projection/map_events.gd) uses real vehicles, the solver and Chart on the [#223 parent](https://github.com/NightTrek/open-space-program/commit/1ba34c323a3d32e2c299c2a3f3ff52e731542741). It mounts a test surface with the #204 enlargement and pointer transform. The first image shows the original layout in the same run, before the controls are mounted. The production host, clock strip, forecast ruler and maneuver action are separate work in [#233](https://github.com/NightTrek/open-space-program/issues/233). This branch leaves the standard game entry unchanged.

## Reproduce the selection

1. Start with a capsule at 12.72 m rising at 8.2 m/s. Pin the projected ground crossing and click the old apoapsis caption, away from the trajectory. On the parent, `PROJUI.events.exact_caption` found an empty sample instead of +0.874683187883988 s. The first run had one failure in two assertions.
2. Mount the event controls once with `Events.new().mount(deck)` after mounting the expanded inspector. Click **AP**. The sample must match the solver value exactly. Click just inside the crossing dot to check a second selection.
3. In orbit, Tab to **AP**, press Enter, move to **PE** with the D-pad, press A and leave focus with B. Check zoom, pan and rotation before selecting a new point. On the third revolution **AP** gives +9432.60421193435 s. Returning to the detailed view preserves the pin and restores the original label pixels.
4. Try a trajectory tangent to the atmospheric boundary. **Atmosphere in** and **PE** both occur at +0.0 s. The active name follows the chosen control even though time and position coincide.
5. Pan until entry leaves the viewport. The warning remains at the edge. A report, missing forecast or grounded vehicle must leave no hidden marker in focus.

The first native review found a pin hiding the current ship and atmospheric labels crossing the vertical path. Both new regressions failed before the adjustment. They now check the arrow pixels and the clear path between the warnings. Controller events are synthetic. The checks inspect accessible names and descriptions without testing a physical gamepad or screen reader.

## Check a changing forecast

On the short ground track across the date line, hold Shift and roll down twice, pausing between steps. The last two windows show just **AP**. At `d3a1b19`, the second step left the marker and hit target 94.08 px behind the fitted path until a click. The regression compares the point with the chart before each click. It also covers an inertial rotation followed by a request beyond ground contact, where the fit changes even though the end time stays the same.

Start a right drag on **AP**, then move it offscreen and release. Moving the pointer freely must leave the map still. Repeat from open space to check that hiding **AP** lets the original map drag finish. A press on one vehicle followed by release over another vehicle’s label must leave the second vehicle unpinned.

## Run the focused checks

Run from the project root. The second pass needs a display.

```sh
for suite in map_events plot_captions marker_labels projection_ui
do
  python3 tools/check.py --suite "$suite" --phase-timeout 0 --jobs 1
  python3 tools/check.py --suite "$suite" --rendered --phase-timeout 0 --jobs 1
done
```

The clean parent passed 16 caption checks and 46 marker checks. The shared plot checks below ran on `d3a1b19`. The follow-up changed only the optional event layer, its tests and this guide. The expanded event run reproduced all six images byte for byte.

| Suite | Headless | Rendered |
|---|---:|---:|
| `map_events` | 86 | 94 |
| `plot_captions` | 16 | 30 |
| `marker_labels` | 46 | 46 |
| `projection_ui` | 44 | 70 |

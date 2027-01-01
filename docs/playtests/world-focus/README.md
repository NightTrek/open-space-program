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

## Reproduce the check

```sh
python3 -B tools/check.py --suite world_focus --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite world_focus --jobs 1 --phase-timeout 0 --rendered
```

The replay drags from (260, 470) through (340, 470) to (860, 470). In the quick-release case the last motion and release arrive together, followed by a simulated A tap after layout. With the test and manifest alone on [the base](https://github.com/NightTrek/open-space-program/tree/661561e0c04faa918ac9a7532eaf4a9cca779705), the first failure is `PROGRAM.world_focus.enter.focus`. Headless went from 60/68 to 68/68. The rendered run went from 62/70 to 70/70, including the two native captures.

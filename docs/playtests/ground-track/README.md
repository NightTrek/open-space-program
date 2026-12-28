# Where did this flight launch?

On **Ground track**, the white arrow follows the ship. A gold square stays at
its launch point on this body. When the two coincide, four gold corners
surround the arrow. Selecting a pad for the next flight leaves this one alone.

![Spire in orbit at 141.72° W with the gold launch square at the eastern edge of the ground track.](after_orbit_wide.png)

## Compare the same flights

Open either link at full size. Each pair shows the same pause and layout
before and after [#229](https://github.com/NightTrek/open-space-program/issues/229).
The two orbital examples use separate Spire flights. Swift stays on the runway.

| Flight and view | Before | After | Where to look |
| --- | --- | --- | --- |
| Swift, 41.6° N, 179.987° E | [Centre square](before_swift_wide.png) | [Saved runway](after_swift_wide.png) | Four corners at the right edge surround the arrow after a save, restore and change of the next pad. |
| Swift, north pole | [Top edge](before_north90_wide.png) | [Polar arrow](after_north90_wide.png) | The arrow and mint ring fit under the flight controls. |
| Swift, 82° S, 179.987° W, F3 | [Scale overlap](before_west82_desk.png) | [Scale clear](after_west82_desk.png) | The arrow and corners sit above the 1.0 Mm bar at left. |
| Spire, 179.987° E, T+7 min | [Equator](before_orbit_wide.png) | [Eastern launch](after_orbit_wide.png) | Follow the track across the date line. The ship is now in the west. |
| Spire, 170° W, T+7 min | [Western track](before_west_wide.png) | [Western launch](after_west_wide.png) | The gold square marks the start of this flight on the left. |
| Swift, south pole, F3 | [Bottom edge](before_south90_desk.png) | [Full arrow](after_south90_desk.png) | The arrow and four corners fit above the bottom margin. |

## Fly the comparison

Use a fresh test profile for a manual flight. **Saving twice can replace
both your current workshop and its backup.** To leave them untouched,
[run the automated comparison](#reproduce-the-captures) instead. It saves
under a separate name for each test.

1. In Assembly choose **Library → Examples → Swift**.
   On Vela, open **Edit launch point**. Set latitude to **41.6°**, east
   longitude to **179.987°** and true bearing to **37°**. Apply the point.
2. Save with **Ctrl+S**, restore with **Ctrl+O**, then **Roll out**. Stay
   paused. In Assembly set the next point to **−22°, 86°, 70°**. Save and
   restore again. Keep the original Swift selected. Return to it with
   **F1 → Resume flight** if needed.
3. Let the confirmation fade. From the exterior press **M**. If the map is
   inertial, press **C** for **Ground track**. Choose **Fit**. The readout
   rounds the eastern longitude to **179.99° E**. Compare both layouts with
   **F3**. The parked arrow marks location here.
4. For the orbital view start a fresh Spire at the eastern point. Use
   **Guide to 150 km** and pause near **T+00:07:00**. Change the next point
   as above, return to the same ship and check **Ground track** again.

At global fit, the map spans 564 × 282 chart pixels, previously 670 × 335.
The extra space near each pole keeps the arrow and distance scale apart.
The wide map also has room for the mint ring. Panning or zooming can still
move a point out of view. Local and inertial fits use their existing transforms.

## Reproduce the captures

Use Godot 4.7.2 and a display. From the repository root run

```sh
python3 -B tools/check.py --suite launch_marker --jobs 1 --phase-timeout 0 --report reports/ground.json
python3 -B tools/check.py --suite launch_marker --rendered --jobs 1 --phase-timeout 0 --report reports/ground-native.json
```

The [fixture](../../../tests/projection/launch_marker.gd) advances guided
Spire to exactly 420 seconds. Swift’s polar flights follow the saved flight
in order at +89°, −89°, +90° and −90° with longitude 0°. The 82° S control
changes longitude from 0° to 179.987° W. The test also checks a real launch
at 0°, 0°, selection after separation, a formation with no pad, a change
of primary, and removing and restoring the origin on a cached path.

For the earlier images use a separate checkout of
[`5fcac546`](https://github.com/NightTrek/open-space-program/tree/5fcac5463723da260ff2a532825dba19bc6f199c)
with only that fixture and its [suite registration](../../../tests/suites/engineering/launch_marker.json)
from this change. Run the same commands there. The earlier build fails the
new checks. The six pairs are original 1280 × 800 Godot captures on Linux
X11 with Mesa llvmpipe. The test waits for the temporary restore message
to clear before comparing repeated draws.

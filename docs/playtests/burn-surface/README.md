# Finding the same coast in Burns

Pause a primary vehicle in an equatorial orbit around Vela. Open **Map** with **M**.
Find a cape or an island near the middle of the disk. Open **Burns** with
**N**, then click **Orbit** to switch to **Plane**. With the map and planner
fitted to the orbital plane, the cape should be in the same direction. Switch
to **Edge** to check the night side. Left-drag the plot to turn the globe. **Fit**
restores the opening angle.

[Map](map.png) · [Old planner](before.png) · [Orbit](orbit.png) · [Plane](plane.png) · [Edge](edge.png) · [After a drag](turned.png) · [Spinning fixture](spin.png)

![The planner in Plane view with the same mountain chain and peninsula as the map](plane.png)

## What the captures show

These unedited 1280 × 800 Godot frames use Myra in a 150 km equatorial
circle, heading east from zero longitude. The fixture enlarges the local
map by 40/23 and leaves the navigation area blank above the planner.
It selects a quarter of the chart interval and passes that time to the
planner as a draft with zero Δv, about T+742.3 s. This tests the two
views directly. The flight, schedule, pin and clock stay unchanged.

The planner samples the same body-fixed relief and seed 368 weather as the
map. The camera controls the ocean highlight. The light and terrain rotate
together into the body frame at the solved time. The coast is illustrative.
Surface contact stays spherical. The exterior camera, system atlas and
other worlds keep their own materials.

## Recheck

Run each command again with `--rendered` on a display.

```sh
python3 -B tools/check.py --suite burn_surface --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite map_globe --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite maneuver_ui --phase-timeout 0 --jobs 1
```

At `806b6e2f`, 12 rendered checks failed, starting with
`PROJUI.burn_surface.track.orbit`. Compare green minus blue at the same
latitudes and longitudes on the planner sphere and **Ground track**.
Exclude the equator and the outer limb. Reversing longitude on the track
tests whether a mirror image could pass. An independent read of the PNGs
using a circular orbit to estimate the fitted camera radius gave these
Pearson correlations.

| Planner view | Points | Old | Revised | Longitude reversed |
| --- | ---: | ---: | ---: | ---: |
| Orbit | 1,095 | −0.012 | 0.864 | −0.090 |
| Plane | 1,152 | −0.033 | 0.910 | −0.135 |
| Edge | 658 | 0.144 | 0.913 | −0.046 |
| Dragged | 783 | 0.037 | 0.783 | 0.202 |
| Rotating Vela | 1,094 | −0.012 | 0.883 | −0.116 |

The rotating fixture uses 0.00014 rad/s at world time 5,000.125 s. Its lit
samples averaged 0.308 luminance and dark samples 0.068. In Edge view the
mean absolute difference at ±179.6° was 0.009 over 39 latitude pairs. All
five `map_globe` captures and the Skein planner image matched the parent
byte for byte on this machine.

For a cost check, one Godot 4.7.2 process alternated the two materials
on one CPU with Mesa llvmpipe. Each block warmed up for two frames and
matched the reference image before timing six redraws and four idle frames
through `frame_post_draw`. Median block averages over three trials were
367 to 301 ms per redraw and 98 to 97 ms idle. These include the rest of
the planner on a shared machine. Hardware GPU cost remains unmeasured.

# Reading Vela from orbit

In a 150 km circular orbit, open the local chart with **M**. On the initial
inertial view, follow the mint flight path past the bright day side and the
dark limb. Right-drag the globe. The broken line passes behind the planet.
Press **C** for Ground track and **C** again to reset to Inertial.

[Original globe](before.png) · [Revised globe](vela.png) · [Rotated view](tilt.png) · [Ground track](track.png) · [Desk](desk.png) · [Airless Skein](skein.png)

![A circular path above Vela's blue atmosphere, two land masses and a dark ocean](vela.png)

These are direct 1280 × 800 Godot captures of the local chart. The desk uses
its normal 1280 × 720 layout. The enlarged examples apply a 40/23 scale to
the world and plot layers, leaving space for the host controls. The fixture
starts over the equator at zero longitude, moving east. The initial camera
faces the south pole with +Y up and −Z right. Ground track has north up and
east right.

The two projections share a body-fixed relief pattern using the existing
seed 368 field. The broad shelves and clouds illustrate the local chart.
Coastlines can differ from the flight and system views. Surface contact stays
spherical. The clearing around +Y, Vela's inspection light, the 80 km atmosphere
and the directions supplied by the chart are unchanged.

## Recheck

Run each command again with `--rendered` on a display to exercise the shader.

```sh
python3 -B tools/check.py --suite projection_ui --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite projection --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite map_globe --phase-timeout 0 --jobs 1
```

The original shader at `6c2378ae` failed five rendered checks. The first was
`PROJUI.globe.repeat.x`. Within the central 60% of the disk radius, compare
the green channel at the old 1,130 km interval (164 px) with the mean of the
correlations at 152 and 176 px. A large positive excess indicates repetition.

| Rendered measurement | Original | Revised |
| --- | ---: | ---: |
| Horizontal excess | 0.858 | −0.090 |
| Vertical excess | 0.858 | −0.009 |
| Mean luminance along opposite lit and dark arcs | 0.896 / 0.891 | 0.556 / 0.116 |
| Near-saturated blue samples on the limb | 159 / 162 | 1 / 162 |
| Bright blue samples 2 px outside Skein | 360 / 360 | 0 / 360 |

The suite also compares fixed surface locations across the three views,
checks the date line, and verifies identical pixels after resetting a paused
view. A separate spinning fixture advances one second to check the frame and
light at the solved time.

For a cost check, a single Godot 4.7.2 process alternated the two shaders
on one CPU with Mesa llvmpipe. Each block warmed up for two frames, matched
the captured image, then timed four redraws through `frame_post_draw`.
The median of three block averages rose from 146 to 159 ms for the globe
and from 271 to 345 ms for Ground track. These timings include software
rendering on a shared machine. Hardware GPU cost remains unmeasured.

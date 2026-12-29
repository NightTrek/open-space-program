# Find your direction over the ground

In flight, press **I** outside a text field to pause and open Oriel. In the detailed **F3** view, the same action is labelled **Oriel / Track I**. The instrument opens on **Home bearing**. The solid arrow shows the direction of travel. The hollow diamond points back to the selected point.

## What changes on the flight strip

| Spire at T+374.05 s | Original | Updated |
| --- | --- | --- |
| Find the instrument at the lower right | [Oriel / Bearing](flight_before.png) | [Oriel / Track](flight_after.png) |
| Hover over it | [Bearing hint](hint_before.png) | [Ground speed, track and bearing](hint_after.png) |

The hint sits on an opaque background so the interval and clock buttons underneath do not show through the letters. Moving away removes it. The compact view has no new controls.

## Read the two pauses

These [manual ascent checkpoints](../manual-ascent/manual-orbit/) use the same vehicle. At both pauses Spire travels east while the launch point lies to the west.

| Open Oriel | Ground speed | Climb | Track | Home bearing |
| --- | ---: | ---: | ---: | ---: |
| [Climb at T+374.05 s](climb.png) | 12.2 m/s | +479.5 m/s | 090° | 270° |
| [Cutoff at T+523.05 s](orbit.png) | 3,419.6 m/s | −16.5 m/s | 090° | 270° |

Press **Escape** or choose **Back to flight** to return. The clock stays paused. For a shorter exercise, [follow Swift through a turn](../../survey-pilot.md#try-a-coastal-circuit). Change the target from your mark to the launch point and compare the distance.

## Repeat the control checks

Use a display for the rendered run. The [controls test](../../../tests/flightline/oriel/controls.gd) checks the button text, space for the caption, focus, typed input, keyboard and pointer actions, and the hint's description and contrast.

```sh
python3 tools/check.py --suite oriel_controls --phase-timeout 0 --jobs 1
python3 tools/check.py --suite oriel_controls --rendered --phase-timeout 0 --jobs 1
```

The images are separate scripted Godot visits at 1280 × 800 using [9bf71fce](https://github.com/NightTrek/open-space-program/commit/9bf71fce21f84d587ce1466ecc912c1b8949306b) and the revised control. Both instrument views match the original captures byte for byte. The tests cover the rendered display and control properties. They cannot establish how quickly a new pilot finds the button or what a screen reader says.

# Read Spire’s centre altitude on the way to Orra

**Centre altitude** measures the height of the vehicle’s centre of mass above the current world’s reference sphere. After leaving Vela, Spire is flying around the star. The top instrument stays with Spire when you switch between flight and the map.

## Compare the same pause

These are full native frames at 1280 × 800, T+633:07:07, from the same Spire save.

| View | [01980f4f](https://github.com/NightTrek/open-space-program/commit/01980f4f60311a83ac57077e7fa1bc5424cc125b) | Revised |
| --- | --- | --- |
| Flight | [Clipped unit](before.png) | [19.723 Gm](after.png) |
| Map | [Clipped unit](map-before.png) | [19.723 Gm](map-after.png) |

The actual height is 19,722,871,833.17 m. One gigametre is a billion metres. At 24 px, Godot needs 187 px for `19722871.83 km` and 122 px for `19.723 Gm`. The instrument has 182 px. The revised readout uses the same 24 px size.

## Try the tooltip on the pad

1. Launch from Assembly and leave the clock paused. Move keyboard focus to **Pause**. Move the pointer over the upper half of the centre altitude number. The [flight readout](pad-flight.png) should stay visible above the exact value.
2. Move the pointer away, press **M**, then focus **Pause** again and hover. On the [map](pad-map.png), check the ship marker directly below the middle of the instrument strip. Move the pointer away. **Pause** should keep focus throughout the hover.
3. If the navigation watch or a save message is visible, the tooltip should stay below it. If a focused map event is in the way, the tooltip moves left. If the event label spans both positions, the tooltip moves below the label.

## Fly the comparison

1. In a fresh Workshop, follow the [Spire parking flight](../../25-interplanetary.md). Start at T+420 s over Vela. For Orra choose a 120 km capture, zero delay, 50% correction and the prograde path in the fourth cell of the bottom row.
2. Rehearse, review and arm the three burns. From this exact start, use the F3 time panel to advance 2278807 s. Save and reopen with the clock paused. The primary should now be Star.
3. Return to compact flight. Hover over the top number. Look for **19722871833.2 m** and the centre-of-mass explanation. Press **M** to open the map.
4. Look below the path for the sample at **Now**. The forecast uses its own format and changes when you inspect a future position. The top instrument keeps showing Spire’s current height. Press **M** again. The unit, selected ship and paused clock should be unchanged.
5. Finish the example through capture. At T+3031:06:27 the top instrument should still read **119.98 km** on both views. Hover again to confirm the star reading has cleared.

## Repeat the shorter checks

Run these commands at the repository root with Godot 4.7.2. The second needs a display.

```sh
python3 tools/check.py --suite flight_height --phase-timeout 0 --jobs 1
python3 tools/check.py --suite flight_height --rendered --phase-timeout 0 --jobs 1
```

The [altitude regression](../../../tests/sandbox/flight_height.gd) runs 116 checks headlessly and 142 with a display. It checks the type size, units and control bounds on the pad, in orbit, at stellar distances and beyond ten trillion metres. A wider reference sphere allows negative heights.

On a display, the test leaves the pointer still while the height changes from 119,980 to 119,981 m. The tooltip and accessible name should update even though both readings round to **119.98 km**. These checks cover Godot’s accessibility properties. Linux screen reader delivery is tracked in [#283](https://github.com/NightTrek/open-space-program/issues/283).

A second flight runs Spire’s 150 km ascent guide for 60 s. The test zooms out, uses Tab and Enter to pin **Ground crossing**, then hovers over the altitude. Both the ship and the event should remain visible. Moving the pointer away should dismiss the tooltip without changing the selection, steering or clock.

For the pictured comparison I used the [four-session transfer](../../../tests/astrodynamics/parking_day.gd) on [67ac91f4](https://github.com/NightTrek/open-space-program/commit/67ac91f4db85131981b5f98f44b3283c64226ee5), reopening independent copies of the departure and arrival saves on each build. At Star the earlier build failed all three width checks. The revised flight → map → flight controls passed at both stops with unchanged clocks, schedules and save files.

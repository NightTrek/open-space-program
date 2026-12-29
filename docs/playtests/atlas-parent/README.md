# Focus Vela from All worlds

When the view is wide enough for Vela and Skein to share one dot, look for the label beside it. If the chart shows only **Vela**, double-click that dot to center the planet. To see Skein, choose it from **Target** and press **Focus**, or zoom in until the moon separates.

## Follow a shared marker

This [test flight](../../../tests/astrodynamics/atlas_parent.gd) uses Dart in orbit around Vela. The clock is paused at T+420 s. A scheduled burn lies 180 seconds ahead and the schedule is disarmed.

1. Open [All worlds with Orra selected](overview.png). Find Vela under the ship and burn markers.
2. Double-click the shared point. The [first release](pin.png) pins the burn at +3m 00s. The clock stays at 00:07:00 and Orra remains the target.
3. The second press focuses the named planet. Check the upper left frame name and the **Target** picker. The pin remains at +3m 00s.

| [Previous focus](before.png) | [Corrected focus](after.png) |
| --- | --- |
| ![The shared dot opened Skein with Dart's orbit outside the view](before.png) | ![The same dot opens Vela with Dart and its scheduled burn visible](after.png) |

The starting chart and the pin matched byte for byte across builds. These 1280 × 724 captures show the Atlas area in Godot. The previous focus comes from [6875a8c7](https://github.com/NightTrek/open-space-program/commit/6875a8c7d085c46e104c4817cd1b2eca878037ad).

## Repeat the check

```sh
python3 tools/check.py --suite atlas_parent --phase-timeout 0 --jobs 1
python3 tools/check.py --suite atlas_parent --rendered --phase-timeout 0 --jobs 1
```

The test sends both press and release pairs through the viewport with the second press marked as a double-click. It also checks a selected moon, exposed portions of both disks, a rotated view, the Vela label, an unlabeled star and an isolated moon. It does not measure the desktop's double-click interval.

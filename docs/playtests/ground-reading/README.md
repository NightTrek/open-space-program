# Keep the launch site in view while reading apoapsis

Hover **AP** on a short ground track. Look for the gold launch square at
the right edge, just below **Apoapsis +7m 25s · 150.01 km**. The ship is
on the other side of the date line, near the left edge.

![Apoapsis and the gold square are both visible at the right edge.](after_2.png)

## Compare the same pause

These 1280 × 800 Godot frames use the same guided Spire at **T+7 min**.
The map has been dragged down to put the launch point in the path of the
readout. The number of steps is the total since **Fit**.

| Shorten forecast | Time ahead | Before | After |
| --- | ---: | --- | --- |
| None | 2,969.12 s | [Full orbit](full.png) | Identical |
| 2 steps | 2,027.95 s | [Square covered](before_2.png) | [Square visible](after_2.png) |
| 4 steps | 1,385.12 s | [AP label changes sides](before_4.png) | [Square visible](after_4.png) |
| 6 steps | 946.05 s | [Square covered](before_6.png) | [Square visible](after_6.png) |

[Move off AP](clear.png) to see the two-step view without the reading.
The before-hover and after-hover frames match at each forecast length.
Only three of the twelve frame pairs changed. In each, the readout moved
up 48 pixels. The AP label and all pixels outside the old and new panel
outlines stayed put. All 56 solid gold pixels now remain visible.

## Fly the same route

1. In Assembly with stock **Spire** on Vela, open **Edit launch point**.
   Set latitude to **41.6°**, east longitude to **179.987°** and true
   bearing to **37°**. Apply the point and choose **Roll out**.
2. Use **Guide to 150 km**. Pause near seven minutes. From the exterior,
   press **M** and switch to **Ground track** with **C**. Choose **Fit**.
3. At 1280 × 800, drag down from (400, 150) to (400, 549). Hover AP
   without clicking it.
4. Move away to (400, 350). Hold **Shift**, scroll down two notches and
   hover AP again. Repeat twice. Follow the AP label if it changes sides.

The [test](../../../tests/projection/launch_reading.gd) sets the launch
point, guides Spire and advances to 420 seconds directly. It sends
rollout and map inputs through Godot’s viewport. It checks the reading,
the gold pixels, camera, event and clock, and verifies that the workshop
and burn queue stay unchanged.

## Repeat the check

Use Godot 4.7.2 from the project root. The second run needs a display.

```sh
python3 -B tools/check.py --suite launch_reading --jobs 1 --phase-timeout 0 --report reports/reading.json
python3 -B tools/check.py --suite launch_reading --rendered --jobs 1 --phase-timeout 0 --report reports/reading-native.json
```

Open `reports/reading-native.images/` for the twelve frames. To see the
original overlap, copy only the test and its
[registration](../../../tests/suites/engineering/launch_reading.json) to a
clean [9688e55e](https://github.com/NightTrek/open-space-program/commit/9688e55e6b42fe8f99afdd37860d688924b3e317)
checkout and repeat. The first failure is `PROGRAM.reading_2.clear`.

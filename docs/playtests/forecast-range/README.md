# Reading range on a flight to Orra

Open-Orbit-Task M50-152 · [Issue #430](https://github.com/NightTrek/open-space-program/issues/430)

**Center range** is the distance between the ship and the center of the target at the inspection time. **Closest on chart** is the smallest center range in the forecast window. Pin the closest pass to compare both at the same instant. Choose **Now** to return to the live reading.

## Dart at Vela

| Before | After |
| --- | --- |
| [![Two rows read 1.73e10 m](dart-before.png)](dart-before.png) | [![The chart distinguishes 17.324 Gm from 17.317 Gm](dart-after.png)](dart-after.png) |

1. Start the `atlas_scale` fixture with the Dart at a circular radius of 1,750,000 m and the range clock at T+420 s. Leave the burn list empty.
2. Open **All worlds**, click Orra's name, and read **Target** before looking for a transfer. Orra’s radius is 650.00 km.
3. Choose **Pin closest pass**, then **Now**. Check the three readings below. The ship, target, queue, forecast and paused clock should stay put.

| Inspection | Center range | Closest on chart |
| --- | ---: | ---: |
| Now | 17.324 Gm | 17.317 Gm |
| At closest pass | 17.317 Gm | 17.317 Gm |
| Back at Now | 17.324 Gm | 17.317 Gm |

The fixture measures 17,324,369 km now and 17,316,861 km at closest pass, a difference of 7,508 km. The panel rounds each value separately to the nearest 0.001 Gm (1,000 km). Subtracting the two displayed values gives 7,000 km.

Run the fixture from the repository root with Godot 4.7.2 available. The rendered run needs a display.

```sh
python3 tools/check.py --suite atlas_scale --phase-timeout 0 --jobs 1
python3 tools/check.py --suite atlas_scale --rendered --phase-timeout 0 --jobs 1
```

The first comparison is `ATLAS.scale.range.now`. The three rendered checks ending in `.ink` look for the label and value strokes on the live Target tab. The other three registered pictures show the proposed transfer at different scales. They match the base byte for byte.

## Inspect the proposal at the 20 Gm scale

The range changes when you calculate a transfer. Stay on **Orra** and choose **Transfer**. Leave capture altitude at 120 km and earliest delay at zero. Choose **Find transfer window**, then **All worlds** and **Plane**. Zoom out seven wheel steps at the center of the plot. The 20 Gm bar measures distance on the map.

Click the **Orra** badge to reopen **Target**. The pin is already at the proposed capture. Compare these readings without advancing the clock.

| Inspection | Center range | Closest on chart | At closest |
| --- | ---: | ---: | ---: |
| Proposed capture | 770.00 km | 770.00 km | +124.85 d |
| Now | 17.324 Gm | 770.00 km | +124.85 d |
| Pin closest pass | 770.00 km | 770.00 km | +124.85 d |

The proposed closest approach is 120 km above Orra’s surface, 770 km from its center. The initial 17.317 Gm minimum belonged to the shorter coast forecast. The three proposed burns remain unscheduled. In a separate 1280 × 800 replay, the **Transfer** view and both pinned **Target** views matched the base byte for byte. At **Now**, only the **Center range** digits and unit changed.

## Spire during a transfer

| Before | After |
| --- | --- |
| [![A distant Spire transfer with distances written in scientific notation](spire-before.png)](spire-before.png) | [![A 20 Gm ruler, 11.331 Gm to Orra, and 19.723 Gm altitude above Star](spire-after.png)](spire-after.png) |

For this separate check I used the paused departure checkpoint from the [parking journey](../../../tests/astrodynamics/parking_day.gd) at T+633:07:07. Two scheduled burns remain armed. In the **Orbital atlas**, select Orra, open **Target**, choose **All worlds** and **Plane**, then zoom out seven wheel steps at the center of the plot.

The timeline reads **19.723 Gm** above Star. The target is **11.331 Gm** away. The closest center range stays at **762.41 km**, with the same pass time and orders at all eight scales.

These are original Godot captures on Linux at 1280 × 800. The Dart pair shows the 1280 × 724 Atlas area. The Spire pair shows the entire game window. The before images use the game code at [8661e426](https://github.com/NightTrek/open-space-program/commit/8661e426bbaa37c9fb626b594c62ce7c1c191029).

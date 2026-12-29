# See the chaser when the ports are far apart

These two Spires are secured at separate pads on Vela. Their port faces are 1,515.857 km apart. The range is paused at T+0. In **Chase**, look just left of the blue circle. The nearby Spire should extend from its highlighted port towards the limb.

| Before | With the camera fix |
| --- | --- |
| [![The blue marker floats over Vela with no visible chaser](before.png)](before.png) | [![Spire is visible at the same marker](after.png)](after.png) |

**Behind port** describes the geometry. These ships have no active jets. This is a visibility check, and neither ship can fly a docking approach from this setup.

## Try the same view

1. In a new Workshop add a **Haven 125** to the top of the stock Spire. Use an equatorial Vela pad facing east, at about 54.55° west. Roll out, cut thrust and secure the ship. Repeat at 2° east with the clock still at zero.
2. Select the older flight. Open **F3 → Flights → Pair flights**. Leave jet activation off. Check the [preview](preview.png), then choose **Take control of both**.
3. Scroll in the Exterior view and choose **Fit**. Try **Port**, **Instruments**, **Chase** and **Exterior**. The clock should still read zero. Press Escape to leave the console.
4. For the [nearby Port view](near.png), start over with longitudes 1.999° east and 2° east. The port faces are about 27.93 m apart.

## Reproduce the checks

The 1280 × 800 captures use Godot 4.7.2 and the Compatibility renderer. The far replay used longitudes −54.549543482764° and +2°. It used the Workshop pad, rollout, cut and secure operations, then sent pointer and key input through the viewport. The original replay logged 21 renderer errors and failed seven depth checks. The revised replay passed all 59 checks without a renderer error. The near replay kept the 1.875 mm near plane.

The [regression](../../../tests/observer_depth.gd) includes a 111.680 km pair, close collars and more distant views. Check the renderer output as well as the assertion count. The camera changes the projection of the models only. The flight positions, ports and clock still come from the original paired state.

```sh
python3 tools/check.py --suite observer_depth --phase-timeout 0 --jobs 1
python3 tools/check.py --suite observer_depth --rendered --phase-timeout 0 --jobs 1
```

At planetary separations a remote hull may be smaller than one pixel. Its sight marker is still useful. The clipped **Up** value in the two Chase images is [a separate readout issue](https://github.com/NightTrek/open-space-program/issues/399).

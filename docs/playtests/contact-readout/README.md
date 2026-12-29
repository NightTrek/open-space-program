# What happened when each stage touched down?

In **F3**, read **Inertial speed** for motion now. **Peak impact** is the greatest inward speed recorded at a ground contact point, measured along the surface normal before the impact response. It can come from an earlier contact, including one before separation. It does not measure damage or establish that a vehicle survived.

## Bring both sections back

1. Fly a fresh Spire. Open the detailed view with **F3** and stay paused. Advance 1 s. The vehicle is still on its original pad.
2. Stage, set **Full**, then advance 12 s. Cut the throttle, stage again and advance 30 s.
3. At T+43 s, compare the status and the left instruments. The Primary is on the surface. Its speed is 0.0 m/s, yet its peak impact was 103.50 m/s.
4. Open **Flights**, choose Stage 1, then return to Primary. The stage is secured with its own peak of 103.14 m/s. The event strip still shows the most recent event for the whole flight.

| [Earlier view](before.png) | [Detailed view after touchdown](after.png) |
| --- | --- |
| ![At T+43 the old header says PAD and the instruments show zero current speed](before.png) | ![At T+43 the header says ON SURFACE and the peak appears below current speed](after.png) |

[Compare both entries in Flights](flights.png) · [Inspect Stage 1](stage.png) · [Read the peak explanation](detail.png)

## Lift off again

On Primary, choose **Secure** and save. Release it while it is still supported. The peak remains visible. Choose **Full** and advance 3 s. [The restored airborne view](relaunch.png) shows ascent and live speed. The historical peak stays in the flight record and leaves the display.

The [regression](../../../tests/flightline/contact_readout.gd) checks both selections, the real hover popup, release, relaunch, restore and backup. It also splits a second stack before liftoff. A touchdown on the upper section must not give the restrained booster a return label.

```sh
python3 tools/check.py --suite contact_readout --phase-timeout 0 --jobs 1
python3 tools/check.py --suite contact_readout --rendered --phase-timeout 0 --jobs 1
```

The paired images are 1280 × 800 Godot frames from [9d931750](https://github.com/NightTrek/open-space-program/commit/9d9317503e4cf6073ff54f937a63f3385d04980d) and the revised detailed view. The original pad and restored ascent matched byte for byte. The test checks accessible text properties. It does not operate a screen reader.

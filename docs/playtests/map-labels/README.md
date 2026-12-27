# Reading the ground track at cutoff

M50-35 · [#130](https://github.com/NightTrek/open-space-program/issues/130) · Godot 4.7.2 on Linux · 1280 × 800

At tick 16,332 of the [manual Spire ascent](https://github.com/NightTrek/open-space-program/issues/78), the labels for **Atmosphere in** and **Ground crossing** overlapped by 35 of their 41 pixels on `9aa3feb10e1ea415ec7c9c5346fd6e2d4d065bda`.

[Before the change](before.png) · [After fitting the track](fit.png) · [After pinning the crossing](pinned.png)

The [flight walkthrough](https://github.com/NightTrek/open-space-program/pull/134) provides the original inputs and readings. The updated view puts 25 pixels between the two captions. Selecting the crossing preserves that separation. A 41-check native replay restored the same paused checkpoint, matched the forecast exactly and saved identical workshop bytes.

## Repeat the flight

1. Use a disposable profile. **Roll out** stock Spire on Vela. Stay paused and fly manually. Click **Full**, then **Stage 0** once.
2. Enter **5** seconds, press Enter to leave the field and click **Advance**. Wait for the pause after every interval. Repeat with **128**, then **1**.
3. At 134 seconds click **Stage 1**. Advance **1** second and press **C** for **Broadside**. Enter **0.1**, leave the field and hold **S** through this advance. Release **S** when paused. Advance **1** more second without steering and click **Cut**.
4. The deck reads **T+ 00:02:16** at 136.1 solved seconds. Press **M** for **Inertial**, then **C** for **Ground track**. At the default fit, look for amber **Atmosphere in +10m 49s** and red **Ground crossing +11m 23s**.
5. Click the red diamond near (853, 352). Check **PINNED** shows **+11m 23s**, **0.0 cm**, **2494.2 m/s** and **0.00° N, 0.02° E**. Both captions and diamonds should remain distinct inside the plot before and after pinning. Roll the wheel one step up and two down over the centre. Check each line still leads to its event. Double-click to fit.

## Automated checks

The AI-assisted regression recreates the forecast from the recorded cutoff position, velocity and tick. It also checks edges, tied heights and crowded markers.

```sh
python3 tools/check.py --suite marker_labels --phase-timeout 0
python3 tools/check.py --suite projection_ui --phase-timeout 0
```

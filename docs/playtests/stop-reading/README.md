# Read Stop in Practice docking

M50-195 · [#536](https://github.com/NightTrek/open-space-program/issues/536)

Compare **Stop** with **Axial gap**. Stop estimates the distance needed to cancel the current closing speed if reverse thrust acts immediately. Allow extra room for the jets to respond and the craft to turn. **No braking** means the ports are closing with no reverse thrust available along that axis.

## Try it paused

1. Use a fresh session. **Roll out** Spire, press **F3** and choose **Flights → Practice docking**. Keep Plover, Beacon House, the 40 m gap, 0.08 m/s closing speed and **✓ Activate jets**. Choose **Create two flights**, then **Port**.
2. Click the seconds field beside **Play** and press **End**. Hover over **Stop 3.2 mm**, beside **Speed**. Expect one explanation below **Closure +0.080 m/s**. Move into the sight to dismiss it, then try the other end of the text. Check that the caret stays after **1** and the clock stays paused.
3. Repeat in **Instruments**. Check that **PORT ATTITUDE** and its dial stay visible. After dismissal, press **Tab** twice. Focus should move to **Advance**, then **Brake**. Leave both unpressed.

## Check the target and the wording

For each row, choose **‹ Range → Flights → End approach**, then **Flights → Practice docking**. This creates another pair when you choose **Create two flights**. Set the signed offsets in metres before creating the pair. Select **Port** at its original zoom and hover again.

| Right offset | Up offset | Activate jets | Expected result |
|---:|---:|---|---|
| 1.6 | -0.8 | Off | **No braking** explains “No reverse thrust to counter the closing speed.” |
| -6 | -6 | On | **Stop 3.2 mm** returns. Help opens on the left so the green target at upper right stays visible. |
| 10.5 | -8.17 | On | The target is at upper left. Help stays on the right. |

Before moving on from the -6 m pair, cycle from **Port** through **Instruments**, **Chase** and **Exterior** back to **Port** with **C**. Leave any text field with **Esc** first. Re-hover after each change if needed. Help should return to the left only in Port for this pair. With the text field closed, **B** selects Brake. The clock stays paused until Play or Advance.

## Compare the sight

These 1280 × 800 captures use the -6 m pair. Look for the green target at the upper right of the sight. The pointer stays over the Stop value while the explanation appears on the left.

| Before hover | While hovering |
| --- | --- |
| ![Port sight with the green target above and right of the centre](sight.png) | ![Stop explanation on the left and the green target still visible](clear.png) |

With the last pair in the table, the green target moves to the opposite side.

![Stop explanation on the right, clear of the left-hand target](left.png)

## Verify

```sh
python3 -B tools/check.py --suite docking_offset --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite docking_offset --jobs 1 --phase-timeout 0 --rendered
```

The suite checks the numeric popup, focus and Godot accessibility text. Check the visible **No braking** popup, camera cycling and upper-left target manually. The value is visible with keyboard navigation. Opening its explanation requires a pointer. Screen-reader output remains unverified.

AI-assisted playtest guide.

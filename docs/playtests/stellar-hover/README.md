# Select Vela where its name crosses the coast

1. Follow [Spire’s flight to Orra](../orra-name/README.md#replay-from-assembly) through step 5. Stop at **T+633:07:07**, with the flight paused and both remaining burns armed.
2. Reopen the game. In Assembly press **Ctrl+O**, then **F3**. Choose **Map → Open atlas**. Select **Target / Orra**, open the **Target** tab and choose **All worlds → Plane**.
3. At 1280 × 800, count pixels from the top left of the full game view. Place the pointer on the star at **(464, 388)**. Scroll down two notches with Shift released. Look for the **10 Gm** scale at lower left.
4. Choose **Now**. Approach the blue **Vela** name from inside the loop, just above and left of the triangular ship marker. Move to **(512, 307)**. Press and hold the left mouse button without moving. The name should stay under the pointer, with **NOW +0.0 s** below and **Orra** on the right.
5. Release once. Look for the amber **Vela** name and **Target / Vela**. The star, zoom and live clock should stay put.

| Gesture | Before | After |
| --- | --- | --- |
| Hover | [Preview jumps ahead](hover-before.png) | [Vela stays in place](hover-after.png) |
| Release | [Orra stays selected](target-before.png) | [Vela becomes the target](target-after.png) |

## Try the exposed route

Select **Target / Orra** and **Now** again. Move just below the right end of Vela’s name near **(527, 320)**. Look for **PREVIEW** and a positive delay. Moving into empty sky should restore **NOW**. Click the exposed route once. **PIN** should persist when you move away. Choose **Now** to clear it.

To select a world by keyboard, Tab to the destination list beside **Focus**. Press **Enter**, use the arrows to find **Target / Vela** and press **Enter** again.

## Repeat the checks

Run from the project root with Godot 4.7.2. Both rendered runs need a display.

```sh
python3 -B tools/check.py --suite atlas_parent --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite atlas_parent --phase-timeout 0 --jobs 1 --rendered
python3 -B tools/check.py --suite parking_day --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite parking_day --phase-timeout 0 --jobs 1 --rendered
```

The [hover phase](../../../tests/astrodynamics/parking_day.gd) restores the departure before the correction. It also checks the same click from a preview and a pinned time. For a fast zoom, it moves onto the newly projected correction diamond before the next draw and checks the preview again after that draw. The rapid zoom check covers motion only. For the click test, let the zoomed view draw first. Clicking before the new view appears can still select the previous name.

The [parent selection checks](../../../tests/astrodynamics/atlas_parent.gd) use a second flight at T+420 s. Choosing Vela hides Skein’s name. In Plane view this exposes the route under Skein’s name. If you first rotate the camera with a six-pixel drag, selecting Vela moves its name and exposes the route underneath it. In both views the first motion over the exposed route should give the same preview as a second motion after the chart redraws.

The screenshots show hover and release starting from **Now** at 1280 × 800. The native game does not include the desktop pointer in the capture. Use the coordinates above to replay it.

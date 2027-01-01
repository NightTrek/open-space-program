# Read centre altitude over clouds and space

[M50-177 · #501](https://github.com/NightTrek/open-space-program/issues/501) · Spire on the pad · 1280 × 800

Look at the tooltip’s second line, especially “the world’s reference sphere”.
Clouds show through the original background. Check that the proposed dark
panel keeps both lines readable in each view.

| View | Original | Proposed |
| --- | --- | --- |
| Flight | [Over clouds](flight-before.png) | [Over clouds](flight-after.png) |
| Map | [Above Vela](map-before.png) | [Above Vela](map-after.png) |

1. In Assembly, choose **Roll out** for **Spire**. Leave the clock paused.
2. Tap **D-pad Down** to focus **Pause**. Rest the pointer over the upper
   half of **6.0 m** under **Centre altitude** at (564, 20). Wait for the
   tooltip without clicking.
3. Move the pointer away. The tooltip should close and **Pause** should
   keep focus. Press **Esc** to clear focus, then **M** to open the map.
4. Repeat the hover with **Pause** focused. Use the same top reading.
   Check that the ship marker stays visible and the clock stays at zero.

The captures use simulated controller and pointer input. The rendered
`flight_height` checks measure the open tooltip against light and dark
backgrounds in both views.

```sh
python3 -B tools/check.py --suite flight_height --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite flight_height --jobs 1 --phase-timeout 0 --rendered
```

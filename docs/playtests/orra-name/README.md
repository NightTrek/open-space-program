# Find Orra after the correction

At T+1812:02:39, look just below Vela and to the left of **Spire · NOW**. The amber brackets near (520, 573) mark Orra. The ship has finished its second burn. Only capture remains on the **Schedule**.

[Before · brackets alone](before.png) · [After · follow the line to Orra](after.png)

## Replay from Assembly

Use a fresh workshop at 1280 × 800. Each time you reopen the game, press **Ctrl+O** in Assembly to restore the flight, then **F3** for the detailed panel.

1. Choose **Roll out** for stock **Spire** on Vela. Press **F3**, then **H**. Keep 150 km and 90°. Choose **Guide to orbit** and stay paused.
2. Enter `420` beside **Play** and choose **Advance s**. At **Orbit established** and T+00:07:00, press **Esc** and choose **Save all**.
3. Choose **Map → Open atlas**. Select **Target / Orra**, then **Transfer → Compare** with 120 km and zero delay. When the grid finishes, select the fourth cell in the bottom row. Check **Prograde** and 50% correction.
4. Choose **Show on atlas → Fly rehearsal**. Wait for **Rehearsed**, then choose **Review 3 burns → Use 3 burns → Arm schedule → Save all**.
5. Reopen the game. Enter `2278807` seconds and choose **Advance**. At T+633:07:07, open **Map → Open atlas**, check **Star**, then **Save all**.
6. Reopen again. Press **N**, choose **To next burn**, then **Advance** by `0.125` seconds. Choose **Save all** during ignition. Return via **‹ Flight** and **Advance** by `599.996732899` seconds.
7. At T+1812:02:39, open **Map → Open atlas**. Choose **Target / Orra → All worlds → Plane**. Leave **Orbit** open. Move the pointer over the middle of the amber **Orra** name near (432, 546) and click it. **Target** should open with the same zoom, **NOW** time and paused flight.

## Repeat the checks

Run from the project root with Godot 4.7.2 and a display for the second command.

```sh
python3 -B tools/check.py --suite parking_day --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite parking_day --phase-timeout 0 --jobs 1 --rendered
```

The automated launch sends Guide and Pause together before the first tick. The manual route uses Departure to keep the clock still. The final stop is 6,523,359.820833334 seconds. The atlas uses the last completed tick at 6,523,359.816666667 seconds.

The replay checks the name, connecting line, click and unchanged save. The name sits clear of the plotted paths. Its thin connecting line crosses a trajectory near the brackets. This case leaves other zoom levels, crowded fleets and physical mouse input untested.

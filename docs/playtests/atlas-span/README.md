# Keep the pin when editing Span

**Span** sets the length of the forecast. **Delay** shows how far the pin is from the live clock. To jump to the midpoint of a new forecast, enter its length and click halfway along the ruler. You can leave the cursor in **Span** while you do this.

## Try a twelve-second jump

1. Fly Spire and open the flight controls with **F3**. Choose **Guide to orbit** at 150 km, pause and advance 420 seconds. Leave the burn schedule empty.
2. Press **M** and choose **Open atlas**. Set **Span** to 120 s and press Enter. Set **Delay** to 8 s and press Enter.
3. Change **Span** to 24 s. Leave the field active and click the middle of the ruler. Look for **PIN +12.0 s**.
4. Hold **Advance to pin**. The ship stays at T+420 s until you release the button. After release, check the clock at T+432 s.

| Stage | Earlier behavior | With the fix |
| --- | --- | --- |
| Midpoint | [+60 s](midpoint_before.png) on the old scale | [+12 s](midpoint_after.png) on the new scale |
| Holding Advance | [Pin moves to +24 s](held_before.png) | [Pin stays at +12 s](held_after.png) |
| After release | [T+444 s](settled_before.png) | [T+432 s](settled_after.png) |

## Check the other inputs

Pressing Enter before clicking the ruler gives the same 12 s jump. An unfinished span such as `1e-` keeps the previous 120 s scale and displays a warning. Choosing the midpoint then advances 60 s. The [regression](../../../tests/astrodynamics/atlas_span.gd) checks both button edges, the requested interval, the actual tick, fuel, control ownership and the schedule.

```sh
python3 tools/check.py --suite atlas_span --phase-timeout 0 --jobs 1
python3 tools/check.py --suite atlas_span --rendered --phase-timeout 0 --jobs 1
```

These are 1280 × 800 Godot captures from [6875a8c7](https://github.com/NightTrek/open-space-program/commit/6875a8c7d085c46e104c4817cd1b2eca878037ad) and the revised console.

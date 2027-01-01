# Read the encounter time on the way to Orra

Look for **ENCOUNTER +124.71 d** near diamond 3. The **d** means days from the paused flight clock. On this route, hours separate entry into Orra’s sphere from the capture burn.

| Camera at 1280 × 800 | Original | Updated |
| --- | --- | --- |
| Fit | [Clipped delay](review_before.png) | [Full delay and unit](review_after.png) |
| Pan 254 px right | [Clipped near the edge](pan_before.png) | [Shorter connector](pan_after.png) |

## Fly the comparison

1. Start with a fresh workshop, **Spire** on **Vela**. Choose **Roll out**. Press **F3**, then **H** for **Departure**. Leave **Height** at 150 km and **Bearing** at 90°. Choose **Guide to orbit** here. Check **Vertical departure** and **Paused**.
2. Leave **Play** off. Replace the `1` beside **Play** with `420`. Click **Advance s** once. Wait for **Orbit established**, **T+ 00:07:00.00** and **Paused**. Press **Esc**.
3. Click **Map M** and **Open atlas**. Open **Target / Skein**, move down to **Target / Orra** and press **Enter**. Click **Transfer**. Leave **Capture altitude** at 120 km and **Earliest delay** at 0 s. Choose **Compare**.
4. Wait for **65 viable paths / 70 trials**. Leave **Correction / % of coast** at 50.0. Click **• 2006**, fourth cell from the left in the bottom row. Check **Prograde**, **2006.04 m/s** and **Depart after 1944421.284 s**.
5. Click **Show on atlas**, then **Fly rehearsal**. Wait for **Rehearsed** and **Max altitude error 35.40 m**. Click **Review 3 burns**. Look near diamond 3 in the Burn planner. Read **ENCOUNTER +124.71 d** above **Star 2.48e10 m**. The encounter marks entry into Orra’s sphere. Capture comes later.
6. Right-drag across the plot to pan right. At 1280 × 800, try dragging from (400, 350) to (654, 350). Release and check the final **1** and **d** again. Click **Fit** to recenter.
7. To keep the proposal, click **Use 3 burns**. This replaces the schedule. The chart switches from an engine trial to an estimate that treats each burn as instantaneous. Choose **Arm schedule** only if you want guidance to take control now. Stop when the button reads **Disarm**. Check **3 scheduled / 0 flown** and **T+420.00 s**. The ship is still over Vela.

## Read the schedule

[Use 3 burns](use.png) keeps the same three times and shows a new fuel forecast. [Arm schedule](arm.png) hands control to the burn program. Both pictures show T+420 s with 2,920.65 kg still available. This check ends before the first burn.

These are original Godot 4.7.2 frames from a scripted flight through the game controls. The replay also checked offsets of 250 and 265 pixels and a return to centre. The visible cards can change as you move the camera. A long label can use a shorter connector when it is near the edge.

## Repeat the checks

The [event label test](../../../tests/maneuvers/event_units.gd) checks the title and distance, nearby markers and placement close to the boundary. The [existing label test](../../../tests/maneuvers/burn_labels.gd) covers the standard planner views. Run both from the project root. The rendered commands need a display.

```sh
for suite in event_units burn_labels
do
    python3 tools/check.py --suite "$suite" --phase-timeout 0 --jobs 1
    python3 tools/check.py --suite "$suite" --rendered --phase-timeout 0 --jobs 1
done
```

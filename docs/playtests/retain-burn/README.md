# Return to an unfinished burn

1. Guide Spire into a 150 km orbit and pause at T+366 s. Open [Burns](../../14-maneuvers.md) with **N**. Set **Epoch** to `455` and **Tangential** to `30`. Choose **Add burn**, then **Arm schedule**.
2. Choose **+ New burn**. Enter `580` and `12.750` in the same fields. Click **Flight** without adding this burn. Advance 110 seconds.
3. At T+476 s press **N**. Check **0 scheduled / 1 flown**. The burn at T+455 s spent fuel. The second burn is still a forecast. **Add burn** schedules it. Arming remains a separate choice.

## Before

At [ef473182](https://github.com/NightTrek/open-space-program/tree/ef473182ce3beea64cca261bbe93255ab33b6605), opening Burns after the first maneuver finished replaced the unfinished values with `536.0` and `0.0`.

![Spire at 476 seconds with a reset draft and no second burn marker](retain_burn_before.png)

## After

The fields read `580` and `12.750` again. The **Unapplied** label, six handles and yellow timeline tick identify the draft. The [#248 test](../../../tests/maneuvers/retain_burn.gd) also repeats the flight while watching Plover. Return to Spire before opening Burns. Opening Burns on another vehicle resets the editor. Unapplied edits stay local to the planner and are excluded from saves.

![Spire at 476 seconds with an unapplied 12.750 m/s burn at 580 seconds](retain_burn_return.png)

If you were editing the burn that just flew, check the epoch before choosing **Add burn**. A burn set in the past can fire when you arm and advance. A later burn still on the schedule keeps **Update burn**.

On a visible draft, type `.` in **Epoch** and `1.250` in **Outward**. Drag **P+**. Both entries stay intact while the handles show the last valid forecast. Finish the time to refresh the plot, rehearse or schedule the change. Advancing the flight clears the old marker.

## Reproduce

Both images are unedited 1280 × 724 captures of the planner in Godot 4.7.2 on Linux with software rendering. The test adds the docking practice pair so it can select Plover. Run in a checkout with a display to recreate the second image at `reports/rendered-retain_burn.images/retain_burn_return.png`. Omit `--rendered` to check the same commands headlessly.

```sh
python3 -B tools/check.py --suite retain_burn --rendered --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite maneuver_ui --rendered --phase-timeout 0 --jobs 1
```

# Which burn flies first?

**Arm schedule** flies the scheduled burns in order. The first burn’s time
and magnitude appear below the button. The plot can include a different
burn while you edit. Choose **Update burn** to put that edit on the
schedule. **Save** in the header writes a workshop checkpoint with the
schedule as it stands.

## Try two different orders

1. Roll out **Spire** from a fresh vertical bay. Leave the 150 km target,
   choose **Guide to orbit**, then pause. The automated run sends both
   clicks at T+0.00 s and advances 420 seconds. If the clock has already
   moved, advance by the remaining time to **T+420.00 s**.
2. Press **N** for **Burn planner**. On **Burn**, enter `500` for Epoch and
   `30` for Tangential. Leave Outward and Normal at zero. Choose **Add burn**.
3. Choose **+ New burn**. Enter `540` and `20` and choose **Add burn**.
   Leave the second burn selected and change its values to `480` and
   `12.5`. Press **Escape** to leave the field. Keep the clock paused.

| At T+420.00 s | Forecast starts with | Arm schedule starts with |
| --- | --- | --- |
| Pending edit | T+480.00 s, 12.500 m/s | T+500.00 s, 30.000 m/s |
| After header Save | T+480.00 s, 12.500 m/s | T+500.00 s, 30.000 m/s |
| After Update burn | T+480.00 s, 12.500 m/s | T+480.00 s, 12.500 m/s |

![The pending 480 second edit with Update burn highlighted. The first scheduled burn is still at 500 seconds.](edit.png)

## Check which burn arms

1. Choose **Save**, then **Arm schedule**. Check the armed time and
   magnitude. Choose **Disarm** before advancing. Both burns remain
   scheduled and the pending edit remains in the planner.
2. Choose **Update burn**. Pressing **Enter** in a valid burn field also
   applies the edit. Check that the first scheduled burn now matches
   the forecast.

## Review a transfer and interrupt a burn

1. Choose **Target**, then **Fit**. Press **Tab** to focus **Burn**. The
   underline stays on **Target** until you press **Enter**. Select
   **Target** again. Start **Rehearse** and choose **Stop forecast**
   while it is running. Look for “Forecast cancelled.”
2. Return to **Flight** and open **Map → Open atlas → Transfer**.
   Leave Skein selected. Choose **Find transfer window → Review burns**.
   The offered transfer appears on **Target**. The two scheduled burns
   remain in place until you choose **Use both burns**.
3. Choose **Use both burns**, then **Undo** to recover the schedule above.
   Set the forecast duration to `120` s and choose **Arm schedule**.
   The clock is still at **T+420.00 s**.
4. Choose **To next burn**, then **Advance** by `0.5` s. Open **Results**
   at **T+480.50 s**. Choose **Disarm** during thrust. The interrupted
   burn keeps its record and the T+500.00 s burn stays scheduled.

![Results during the burn that began at 480 seconds. Disarm can interrupt it and keep its progress.](firing.png)

If you stopped a rehearsal before opening the transfer, the hint below
the time ruler can still say “Forecast cancelled.” That message refers
to the earlier rehearsal. The new proposal is available on **Target**.

## What the checks cover

The automated run opens the production sandbox in a disposable slot.
It sends the guide, pause, advance, editing and flight inputs through
the viewport. It reads the checkpoint into a separate workshop, compares
the complete saved burn queue and checks the active command before and
after applying the edit. The transfer comes from the atlas solver.
The test stops a rehearsal with two clicks in one frame so the worker
cannot finish between the start and stop requests.

The script checks the visible page marker and pressed state separately
from keyboard focus. It also compares tooltip and accessibility text,
measures the guidance lines and checks the invalid epoch warning. For
manual review, use the Tab key to move the focus ring away from each
selected page. Check the underline, the scheduled time and the units at
normal window size.

Run from the project root with Godot 4.7.2. The rendered check requires
a display.

```sh
python3 -B tools/check.py --suite burn_menu --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite burn_menu --rendered --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite maneuver_ui --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite burn_day --phase-timeout 0 --jobs 1
```

The original controls at `9e58252` failed 26 of the 58 new checks,
starting with `BURN_DAY.menu.edit.action`. After the change, 58 headless
and 63 rendered checks passed, including five original game captures.
The two neighboring suites passed 104 and 119 checks respectively.

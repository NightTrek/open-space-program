# Retry an interval in Sensors

On **Load paths**, **Step** is a number of seconds. Zero is allowed.
A rejected step leaves the clock in its current state. If you are
already playing or advancing to a requested time, that run continues.

## While recording

1. Roll out **Spire** from the vertical bay. Open **Sensors**, select
   **#7 Towline** and choose **Load paths**.
2. Select **Record loads**, **Full**, then **Stage**. Enter `0.25` seconds
   and select **Advance**.
3. Enter `-0.5`. Select **Play** and press **Advance**. The clock and
   readings keep changing. **Enter 0 or more seconds** stays above the
   field, next to the explanation of axial loads.
4. With focus outside the field, press **Space** to pause.

![A rejected step while the load recorder and clock are running](live.png)

## While paused

Open **Applied forces**, enter `1e999` and press **Advance**. This value
exceeds the finite range. The clock stays paused and the force directions
remain visible. Hover over the field for the requirement to enter a finite
number of seconds. Both the field and **Advance** carry that description
for assistive technology.

![The rejected interval and the guide to force directions stay visible together](paused.png)

Replace the entry with `0.125`. The warning clears as you correct it.
Press **Tab** from the field, then **Enter** on **Advance**. One request
moves the clock forward by 0.125 s. **Enter** or **Esc** within the field
releases editing. A second **Esc** returns to Flight.

![The first corrected step has completed and recording continues](retry.png)

The automated example pauses after three live samples. It uses the
equivalent entry `+1.25e-1` to go from **T+0.300 s** to **T+0.425 s**.
Your starting time depends on when you pause. See
[Follow the forces](../../19-loads.md) for more on recording, engine
loads and stage separation.

## Verification

In the original [live view](before-live.png), the first fresh sample
erased the warning. In the original [paused view](before-paused.png),
the warning replaced the instrument note and could survive an edit.

All 67 focused checks passed headless. The native run passed the same
checks and saved three 1280 × 800 frames. Only the instrument note row
changed in the first two frames. The corrected step produced an identical
PNG. The checks also cover zero, a pending advance, returning to the
instrument and a rejected stage command.

```sh
python3 tools/verify.py --suite sensor_step --phase-timeout 0 --jobs 1
python3 tools/check.py --suite sensor_step --rendered --phase-timeout 0 --jobs 1
python3 tools/check.py --suite load_day --phase-timeout 0 --jobs 1
python3 tools/check.py --suite load_paths --phase-timeout 0 --jobs 1
```

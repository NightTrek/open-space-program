# Stop Courier half a second into the turn

At **T+ 04:33:21.21**, compare **Thrust** on the left with the line below **Turn for insertion** on the right. The two routes now pause with the same thrust reading. Guidance is active in all four pictures.

| After advancing 0.467 s then 0.033 s | Before | After |
| --- | --- | --- |
| At the stop | [Coast · 0.00 kN](stop_before.png) | [Ascent · 9.65 kN](stop_after.png) |
| After Restore and H | [Automatic guidance](reopened_before.png) | [Powered guidance](reopened_after.png) |

## Try it on Skein

Use separate disposable profiles. **Save all** moves the last valid save into the backup slot. Keep your usual saves separate.

1. Follow [Courier from Vela to Skein](../courier-journey/) through the extra 3 seconds after **To contact**. Stop before the 33-second relaunch step. Save the secured craft and choose **Restore**.
2. Press **H** for **Orbital departure**. Set **Height** to 120 km and **Bearing** to 90°. While paused, choose **Guide to orbit** → **Manual control** → **Guide to orbit**. The second action checks that you can cancel before liftoff.
3. Enter `1.125` beside **Play** and click **Advance s**. Wait for **Paused** after each advance. At **Powered ascent**, choose **Save all**. This launch checkpoint showed **T+ 04:02:22.35**.
4. Choose **Restore**, press **H** and advance `31.875` seconds. At **Coast to apoapsis**, click **To insertion** once. Zero thrust is normal here. The turn starts when time advances. **Replace the old interval** of `31.875` before continuing.
5. Advance `0.467` seconds, then `0.033`. Read the instruments. Choose **Save all**, reopen the game in the same profile, choose **Restore** and press **H**. The interval resets to `1`. Check thrust again.
6. Advance `13.5` seconds. Both builds reached **Orbit established** with 613.65 kg remaining. Repeat from an independent copy of the launch checkpoint, substituting `0.375` then `0.125` in step 5.

## Why the pause matters

**To insertion** stopped at tick 1968086. Both routes then advanced exactly 60 ticks to 1968146, with **120.00 km** altitude and **641.70 kg** on board. Only the original 0.467 + 0.033 route showed **Demand 30.5%** with **Thrust 0.00 kN**. The other route and both corrected runs showed **Demand 39.7%** with **Thrust 9.65 kN**. Each reading survived Restore.

Converting the remaining ticks to seconds and back left a tiny positive fraction. The pilot acted early and scheduled its next decision for tick 1968152. The engine had cut thrust and received a new throttle demand before the next physical tick. Using the requested stop time keeps the decision due at 1968146 until time advances.

These original 1280 × 800 Godot 4.7.2 captures come from a scripted replay through game controls. The trace supplies the ticks. A short save confirmation at the top can clear between captures. Compare the thrust and guidance instruments after Restore. The replay reproduced the earlier saved state. The original run did not record its internal step sizes.

## Repeat the checks

The [Spire test](../../../tests/autopilot/ascent_stop.gd) compares a direct stop at 0.2 seconds with a stop at 0.002 followed by the same 0.2-second target. It also checks that a rejected rewind leaves a refused staging request recoverable on reload. The unchanged [Courier test](../../../tests/relaunch/day.gd) requests the half-second in one step. The separate two-step replay kept both thrust checks. Only the original 0.467 + 0.033 run failed them, once at the stop and again after Restore.

```sh
python3 tools/check.py --suite ascent_stop --phase-timeout 0 --jobs 1
python3 tools/check.py --suite return_day --phase-timeout 0 --jobs 1
```

Add `--rendered` on a machine with a display.

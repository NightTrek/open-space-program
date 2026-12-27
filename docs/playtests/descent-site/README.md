# Keep a precise Descent mark

## Confirm a point on the pad

1. Roll out Spire in a fresh sandbox. Leave the clock paused and press **L** for **Descent**.
2. With **Free site** selected, type `12.3456789123` for latitude and `721.12345678912` for longitude. Choose **Set site**. The longitude wraps through two full turns. The fields read `12.3456789` and `1.1234568`.
3. Choose **Set site** twice more. The point should stay at its original coordinates. Changing only the latitude should keep the precise longitude. Try the reverse as well.
4. Replace the latitude with `-`. Press **Esc** to leave the field. Descent should stay open. Choose **Set site** and check the numeric entry warning. The previous point and the longitude field should stay unchanged. Repeat with `91`, using **Enter** to leave the field. Choose **Set site** and check the latitude warning.
5. Enter `-0.000000082` for latitude and `-0.000000012` for longitude. The fields should keep your text as you type. After **Set site**, expect `-0.0000001` and `0.0000000`. Both stored coordinates are still negative.
6. Click the survey to set a different point. Confirm the displayed coordinates, then choose **Mark here** and **Clear**. Both fields should be empty, and the clock should still read zero.

![Spire paused on Vela. The latitude is −0.0000001°, the longitude reads 0.0000000° and the site is 2.3 mm away.](site.png)

## Keep or replace a reviewed approach

Use a disposable flight in a [Skein parking orbit](../../18-landing.md). Pause the flight, choose a reachable mark on the survey, then choose **Aim at site** and **Rehearse**. Confirm the displayed coordinates while the rehearsal runs. It should continue. After a successful rehearsal, edit a field and restore the displayed text before choosing **Set site**. The reviewed proposal should remain available.

Choose **Use burns** and leave the schedule unarmed. Confirm the same mark again. The plan and commands should remain intact. Enter a different longitude that rounds to the same seven digits after the decimal point. Choose **Set site**. The new point should cancel the comparison while the displayed number stays the same. The warning should say “The mark changed. Scheduled burns keep their original commands.”

## Verification

Run from the project root with Godot 4.7.2. The rendered check needs a display.

```sh
python3 tools/check.py --suite descent_site --phase-timeout 0
python3 tools/check.py --suite descent_site --rendered --phase-timeout 0
python3 tools/verify.py --suite descent_controls --phase-timeout 0
python3 tools/check.py --suite locked_values --phase-timeout 0
```

The entry phase uses the stock sandbox. The aimed phase starts a separate sandbox with a Wayfinder pod, a Drum filled to 30% and a Kite in a circular 120 km Skein orbit inclined by 32°. The setup ends before the scene accepts input. The test stages the vehicle, runs and cancels rehearsals, and loads an unarmed schedule through the Descent controls. It changes longitude from `4.000000013` to `4.000000014` degrees. Both display as `4.0000000`. It checks the mark, reviewed result, flight snapshot and burn queue with exact equality.

## Results

On `9e582521` the first difference occurred at time zero in `DESCENT_DAY.site.confirm`. Confirming the displayed fields moved the point from the full input to the rounded coordinates. In **Aim at site**, confirming a mark could cancel a running rehearsal or discard a reviewed approach.

The first completed run passed 32 of 46 checks. One failure came from equating the monitor’s local up vector with the solver’s vector after a second longitude normalization. The corrected test computes the expected site for each step independently and compares both complete records exactly. Repeating it on the same original code passed 34 of 47 checks. Eleven entry checks and two aiming checks failed. Losing the proposal left **Use burns** unavailable, so the six checks that require a loaded draft could not run.

The change passed all 53 headless checks and all 57 rendered checks, including the 1280 × 800 capture and three legibility checks. All 83 Python checks and all 33 Descent controls checks passed before and after the change. The 33 locked-field checks also passed.

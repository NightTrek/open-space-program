# Editing forecast duration in the Burn planner

**Forecast duration** sets how far ahead the plot looks. **Step** sets how far **Advance** moves the clock.

## Fly Courier

1. In a fresh **Assembly**, press **F2** for Engineering. Choose **Library → Courier**, **Save design**, then **Roll out**.
2. Press **F3**. Keep the 150 km target. Choose **Guide to orbit**, then press **Pause** promptly. Enter `420` beside **Advance** and click **Advance**. Wait for **Orbit established** and for **Advancing** to disappear. Check that **Pause** is highlighted before you open Burns. Opening it early stops the clock.
3. Press **N** for Burns. Leave the draft and schedule untouched. Set **Step** to `120` and choose **Advance**.
4. Click **Forecast duration**. Press **Ctrl+A** and type `1`. Use **Ctrl+A** again to replace it with a period (`.`), then once more to replace the dot with `1`. The warning below the ruler should clear before you press **Enter**.
5. Press **Enter**, reselect the `1` and replace it with a dot. Advance another 120 seconds. Once paused, check that the dot and warning remain. The ruler still covers one second. Set **Forecast duration** to `2` to extend it.

Guidance starts at 1×. The test pauses before the first tick and checks orbit at T+420 s. Pausing by hand can put you slightly ahead.

| Courier | Before | After |
| --- | --- | --- |
| T+540 s after Enter | ![Duration reads 1 but the warning remains](before.png) | ![The hint returns to the expired draft epoch](after.png) |
| T+660 s after Advance | ![The dot remains but the hint discusses the draft epoch](advanced-before.png) | ![The duration warning returns below the ruler ending at T+661](advanced-after.png) |

**Check the warning.** Put a dot in **Step** and choose **Advance**. Put a dot in **Forecast duration** and press **Enter**. The Step error should stay. Correct Step to `120`, replace the dot in Forecast duration with another dot and press **Enter**. The warning should now identify forecast duration. **Tab** moves focus without submitting.

## Compare transfer proposals

The automated tests create two practice flights for each 1280 × 800 comparison. They start with a two-second forecast and departure at T+75.5 s. The test advances the clock by an exact interval and sends the edits before the result appears.

| Target tab | Before | After |
| --- | --- | --- |
| T+12.03125 s (shown as T+12.03 s), flight time 120 s, span 183.46875 s | ![The fitted duration replaces a dot typed during Plot transfer](transfer-before.png) | ![The dot stays visible with both burns through T+195.50](transfer-after.png) |
| T+16.08 s, flight time 120.03 s, span 179.45 s | ![Only the time appears at the ruler endpoint](ruler-before.png) | ![A Transfer · View only marker appears at T+195.53](ruler-after.png) |

In the first case, choose **Plot transfer** and immediately replace **Forecast duration** with `.`. When the result appears, check for the dot and the duration warning. Both should remain after **Tab**. In the second case, drag the rightmost **Transfer · View only** marker. The proposal should stay unchanged.

**Check the saved schedule separately.** At T+16.08 s, choose **Use both burns**. Both commands appear in the schedule. Only the first scheduled marker appears. Hover over the right edge of the ruler to read **T+195.53**. Clicking this empty spot can start a draft. If you clicked it, select **Burn 02** from the schedule to restore that burn before widening the forecast. The path starts at the last solved step, T+16.075 s. A 179.45 s forecast from there stops at about T+195.525 s, five milliseconds before the second burn. Enter `180` in **Forecast duration** to see and select the second marker. This changes the visible span and keeps the same commands.

A separate case starts at T+16.11 s with **Departure** at `75.5`, **Flight time** at `120.03` and **Forecast duration** at `2.0`. Choose **Plot transfer**, return to **Forecast duration** and press **End** before the result appears. Once it arrives, type `5` and press **Tab**. The field should read `2.05` and the proposal should clear.

Repeat with the same inputs and leave the fitted `179.42` untouched. **Use both burns** creates a two-burn draft. It stays unarmed. **Undo** empties the schedule. In another run, delete the `7` from `179.42` immediately before clicking **Use both burns**. The forecast should change to `19.42` seconds and the schedule should stay empty.

## Submit the same forecast again

Set **Forecast duration** to `2`. On **Burn**, put a period in **Step** and choose **Advance**. Press **Enter** in the unchanged forecast. The Step warning should stay. Replace the period in **Step** with `120`. Click **Forecast duration** without editing `2` and press **Enter** again. Ordinary guidance should return. Check that the chart still covers two seconds and the clock has stayed paused.

For the transfer check, start a fresh session. Roll out a flight and press **F3**.

1. Open **Flights** → **Practice docking**. Keep the default kit and choose **Create two flights**. Choose **‹ Range**, then **Flights** → **End approach**. Check that Plover is active and the clock is paused.
2. Advance `12.03125` seconds. Wait for **Advancing** to disappear and **Pause** to light up. Press **N** for Burns and choose **Target**. Select **03 / Beacon House** in the companion list. If you already had other flights, the number can differ.
3. Set **Forecast duration** to `2`, **Departure** to `75.5` and **Flight time** to `120`. Replace Flight time with a period and choose **Plot transfer**.
4. Press **Enter** in the unchanged two-second forecast. The transfer warning should stay. Restore **Flight time** to `120` and press **Enter** in the forecast again. This clears the warning without starting a transfer.

## Restore a draft after a rejected step

Use the paused Plover pair from the preceding check. Choose **Burn** with an empty schedule. Use **Ctrl+A** to replace the entire field each time. Move between fields by clicking. Enter in Tangential would add the burn.

1. Set **Forecast duration** to `120` and **P Tangential** to `2`. Note the marker, handles and forecast fuel.
2. Replace the `2` with a period. Wait for the plot to show only scheduled burns. Put a period in **Step** too and click **Advance**. The clock stays paused.
3. Repair Step to `120`, then restore Tangential with a single `2` keystroke. Click **Forecast duration** and press **Enter** without editing it.
4. Check that the original handles and fuel estimate return. The marker on the time ruler alone can look right even when the plot is stale. No burn should be scheduled.

| Paused practice pair | Before | After |
| --- | --- | --- |
| Tangential restored to 2 m/s | ![The chart is still a coast after the repair](draft-before.png) | ![The draft marker and handles are back](draft-after.png) |

Repeat while leaving Step invalid. The repaired draft should reappear and the Step warning should remain.

## Repeat the checks

The [tests](../../../tests/maneuvers/duration_guard.gd) send edits before the solver publishes its result. The Courier test also tries **Rehearse** during the second step. The marker check ends before adoption.

Run from the project root with Godot 4.7.2. The second command needs a display.

```sh
python3 tools/check.py --suite duration_guard --phase-timeout 0 --jobs 1
python3 tools/check.py --suite duration_guard --rendered --phase-timeout 0 --jobs 1
```

# Check the last burn from an earlier receipt

After cutoff, open **Results** and watch the last row before selecting it. On the flight below, the first row is still selected. The third row should now read **Maneuver complete**.

| Before | After |
| --- | --- |
| [![The capture row still says live](before.png)](before.png) | [![The capture row shows completion with the departure still selected](after.png)](after.png) |

## Return to Orra in a saved flight

Use a spare slot for the [Spire transfer from Vela](../../25-interplanetary.md#compare-the-rehearsal-and-the-flight). These timings apply to the recorded route. On a different flight, use the burn indicators and the counts beside **Advance** to find the same stops.

1. Arm the three burns with a 50% correction and 120 km capture. Go to the correction, advance 0.125 s into it and save while paused. Restore the flight with **Ctrl+O**.
2. On the **F3** flight deck, advance to the start of capture. From the recorded checkpoint at T+6522759.8241 s, an advance of **4384711.59 s** puts Spire at Orra while node-3 is firing.
3. Open the burn planner and choose **Results**. The counter should show one scheduled burn and two flown. Select the completed departure, **node-1**.
4. Keep that receipt selected. Set **Step** to **20 s** and choose **Advance**. The counter should now read **0 scheduled / 3 flown**. Reopen the list and highlight **node-3**. Check the caption before pressing **Enter**.
5. Press **Enter** and [read the capture receipt](receipt.png). Its interval in this replay runs from T+10907470.41 s to T+10907487.26 s. The burn took 16.85 s and used 357.469 kg of propellant. The clock has advanced beyond cutoff.

## Keep the list open during a change

A second case uses Aurora and supplies readings directly to the planner. The same option list stays open from [firing](firing.png) through cutoff. The green highlight marks the row that **Enter** would accept. The ring beside node-1 marks the receipt still in view.

| Original list at cutoff | Updated list at cutoff |
| --- | --- |
| [![The highlighted row still says live](held-before.png)](held-before.png) | [![Only the highlighted caption has changed](held-after.png)](held-after.png) |

The [regression](../../../tests/maneuvers/result_status.gd) also replaces a history with another of the same length, interrupts a burn and checks that **Escape** closes the list without choosing a different receipt.

```sh
python3 tools/check.py --suite result_status --phase-timeout 0 --jobs 1
python3 tools/check.py --suite result_status --rendered --phase-timeout 0 --jobs 1
```

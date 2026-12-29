# Read the burn clock at Orra

Open **Burns → Results**. The top clock tells you the age of the flight. **Flight clock** in the selected result tells you when that burn started and stopped. While the engine is firing, the right endpoint follows the flight clock. After cutoff, the interval stays fixed.

## Compare the same two saves

| Selected result | [01980f4f](https://github.com/NightTrek/open-space-program/commit/01980f4f60311a83ac57077e7fa1bc5424cc125b) | Revised | Expected interval |
| --- | --- | --- | --- |
| Correction in progress | [Clipped](before.png) | [Full interval](after.png) | `6522759.70 s  →  6522759.82 s` |
| Capture complete | [Clipped](capture-before.png) | [Full interval](capture-after.png) | `10907470.41 s  →  10907487.26 s` |

These are full 1280 × 800 frames from Godot 4.7.2. The 15 px value needs 214 px for the live interval and 231 px for capture. Both fit in 269 px. The 14 px caption takes 76 of its 92 px. On both pairs, every changed pixel is in the value.

## Fly the comparison

Use a fresh sandbox. These advances are **intervals** for the exact [Spire parking flight](../../25-interplanetary.md). Keep the game paused between steps. A different start time or route changes the times.

1. Guide Spire from Vela to 150 km. Pause immediately and advance to T+420 s. Open **M → Open atlas → Orra → Transfer**. Leave 120 km for capture, zero delay and 50% for correction.
2. Choose **Compare** and the fourth cell in the bottom row, prograde. Choose **Show on atlas → Fly rehearsal**. When the rehearsal finishes, choose **Review 3 burns → Use 3 burns → Arm schedule**.
3. Return to flight and use the F3 time controls to advance 2278807 s to T+2279227 s. Open **Burns** with N, select **To next burn**, set **Step** to 0.125 s and press **Advance**. Check that the engine is firing. Save and reopen while paused.
4. In **Results**, read node-2 and select node-1. The departure ended at 1944871.57 s. Selecting it should leave the clock at T+6522759.82 s.
5. Return to flight. Advance 4389228 s and wait for the advance to finish. Save and reopen. Check node-3, node-2 and node-1 in turn. The top clock should stay at T+10911987.82 s. The three results should retain their own intervals.

The pictured saves came from the [four-session flight](../../../tests/astrodynamics/parking_day.gd) on [67ac91f4](https://github.com/NightTrek/open-space-program/commit/67ac91f4db85131981b5f98f44b3283c64226ee5). Each build opened a separate copy. Across both stops, five width checks failed on the earlier build. The revised build passed all 80 headless and 100 rendered checks, including the selected interval, schedule, vessel, flight clock and save contents.

## Check just the controls

The [short test](../../../tests/maneuvers/burn_clock.gd) supplies sample readings to the actual planner. It covers empty, waiting, live and completed results, keyboard selection in the popup, all seven rows and the absence of flight commands. It takes no trip to Orra. Run from the project root with a display available for the second command.

```sh
python3 tools/check.py --suite burn_clock --phase-timeout 0 --jobs 1
python3 tools/check.py --suite burn_clock --rendered --phase-timeout 0 --jobs 1
```

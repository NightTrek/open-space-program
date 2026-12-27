# When Guide to orbit starts time

Start a fresh sandbox with Spire in the vertical bay. Choose **Roll out** and leave the flight paused.

Compare the [flight deck](deck.png) with [Departure](departure.png) at the same instant on the pad. Both offer guidance. Only the flight deck starts the clock when guidance is accepted.

1. Find **Guide to orbit** below the **150 km** target. **Play 1×** sits inside the same button. Hover over the cue. The tooltip should say that accepting guidance runs the flight clock at 1×. Check that the warning stays clear of the controls.
2. Set the target to `0` and click **Guide to orbit**. Expect a request for a positive altitude. Check that **Pause** remains selected, **Stage 0** is ready and **Play 1×** still appears.
3. Press **H** for **Departure**. Leave **Height** at 150 km and choose **Guide to orbit**. Guidance arms while the clock stays paused. Choose **Flight** to return. The deck now offers **Take manual control** without the speed cue. Click it to cancel guidance.
4. On the deck, enter `165` km and click **Guide to orbit** once. The clock should start at **1×** immediately. Click **Pause**, then **Take manual control**. The target becomes editable and the speed cue returns.

In a disposable profile, save a fresh paused Spire. Choose **Full** and then **Restore**. The saved throttle should return. Check that **Play 1×** is still visible and accepting guidance starts the restored flight at 1×.

On a fresh paused Spire, click **Stage 0**, then **Stage 1**. Open **Flights** and select the detached stage. Guidance should be disabled with no speed cue. For Swift, choose **Assembly → Library → Swift → Roll out**. **Stage 0** is the primary action and **Play 1×** stays legible on the quieter guidance button.

## Reproduce the checks

```sh
python3 tools/check.py --suite guide_clock --phase-timeout 0
python3 tools/check.py --suite guide_clock --rendered --phase-timeout 0
python3 tools/check.py --suite power_panel --phase-timeout 0
```

The focused test checks the accepted speed and a manual handoff before the next physics tick. It exercises Save and Restore in a temporary slot, compares the restored flight snapshot, and checks disabled clicks on a detached stage and a docked vehicle. The docking case uses the aligned practice collars from the power panel test. The rendered run captures the deck and Departure before guidance starts.

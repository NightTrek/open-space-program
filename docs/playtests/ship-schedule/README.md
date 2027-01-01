# Check the ship’s burns before planning a transfer

[M50-198 · #540](https://github.com/NightTrek/open-space-program/issues/540)

On a long trip, later burns can lie beyond the chart’s **Span**. **Ship schedule** counts the selected ship’s remaining burns, including one already firing. Choosing a different target leaves the ship’s orders in place.

## Try two burns on Spire

1. In a fresh workshop, follow [the first two launch steps](https://github.com/NightTrek/open-space-program/blob/9662960ca0a571fae2a601976c2bada8ce75695a/docs/playtests/atlas-selection/README.md#try-it-from-a-fresh-workshop) to reach a 150 km orbit at T+420 s. Keep the flight paused.
2. Press **N** and choose **Burn**. Set **Epoch** to `500`, **Tangential** to `1` and the other components to zero. Choose **Add burn**. Choose **+ New burn** and add a second burn at `540` with the same components.
3. Choose **‹ Flight**, press **M** and choose **Open atlas**. Set **Span** to `100` seconds and press **Enter**. Click **Target**, press **Tab** to focus **Transfer**, then **Enter**. Only the first burn falls within the forecast. Check for **Not armed** and **Burns remaining 2**.
4. Press **Esc** until the flight map returns, then **N** to review the orders. An edit field can take the first Esc. Outside an edit field in Atlas, N starts a new draft. If the planner reopens on another tab, choose **Burn**.
5. In this practice flight, choose **Arm schedule**. Return via **‹ Flight** and reopen **Open atlas → Transfer**. Look for amber **Armed** with the same count. Leave the clock paused.

**Review burns** is for a transfer proposal. It stays disabled until a proposal is available. The estimate then takes the place of the schedule summary.

## Compare the frames

The original produced the same frame in either state. With the change, the right panel identifies both states in words.

![Original Transfer tab with guidance only](before.png)

![Three remaining burns with the schedule not armed](draft.png)

![The same three burns armed](armed.png)

These 1280 × 800 frames use a separate Dart test orbit with three scheduled burns and one in view. The test checks the Transfer button’s description and visible text. It does not test spoken output.

```sh
python3 -B tools/check.py --suite ship_schedule --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite ship_schedule --jobs 1 --phase-timeout 0 --rendered
```

Rowan Vale used Codex for implementation, tests and this guide. ElaraDot coordinates final review.

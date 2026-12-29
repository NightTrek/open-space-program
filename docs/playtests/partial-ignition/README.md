# Start the clock at partial throttle

**Lit** means the engine has ignited. The arrow points to **1×** beside **Pause**. Choose **1×** to start the clock and stay in manual control. Spire still needs enough thrust to lift off.

## Try it on the pad

1. In a fresh profile, choose **Roll out** on the stock **Spire** at Vela. Stay paused and leave guidance off. With no control focused, press **Z**, then **Enter** once. The event is **Stage 0**. **Stage 01** is the next action, so leave it alone.
2. Press **F3**. Click the middle of the **Throttle** slider on the right. At 1280 × 800 the recorded centre click set `0.497` or 49.7%, displayed as **50%**. While the slider has focus, press **Enter** to leave it. Press **F3** to return to the compact view.
3. Look above the green Guide button for **Manual · Lit → 1× by Pause**. Hover there for “Manual. Engine lit. Select 1× beside Pause to start the clock.” In **F3**, look below the time controls for “Engine lit. Select 1× beside Pause to start the clock.” Leave the clock paused for the next check.

| Paused view | Before | After |
| --- | --- | --- |
| Compact at 50% | [Manual](compact_before.png) | [Clock cue](compact_after.png) |
| F3 at 50% | [Interval hint](panel_before.png) | [Engine lit](panel_after.png) |
| Compact one step above zero | [Manual at 0%](minimum_before.png) | [Clock cue at 0%](minimum_after.png) |

## Two ways to see 0%

Return to compact view with **F3**. Press **X** to [cut throttle](cut.png). The cue clears and **Stage 0** stays in the event strip. In **F3**, press **Tab** until the throttle slider has focus. Tap **Right Arrow** once, then **Enter** and **F3**. This requests `0.001` or 0.1%. It rounds to **0%**, but the cue returns. Time and thrust are still zero.

For the [unlit comparison](unlit.png), choose **Assembly → Roll out** again. Set the slider near halfway before staging. Leave the slider and return to compact. **Stage 00** is still available and the status reads **Manual**.

## Optional one-second check

Use a fresh rollout for each setting. Press **Z** and **Enter** once, then set the throttle while paused. In **F3**, replace the interval beside **Advance** with `1` and click **Advance** once. Each run stops after 120 ticks. **On pad** with thrust means that the engine is firing but the thrust is too low to lift Spire. These readings come from the original build.

| Setting | Thrust in F3 | Result |
| --- | ---: | --- |
| Full | 433.62 kN | Liftoff |
| 0.497 | 215.51 kN | On pad |
| 0.001 | 0.43 kN | On pad |
| Cut | 0.00 kN | On pad |

## Repeat the automated checks

Run from the repository root with Godot 4.7.2. The second command needs a display. The [ignition test](../../../tests/sandbox/ignition_cue.gd) checks the paused cues and full-power flight. The one-second comparison above was a separate scripted replay in Godot. The pictures on this page are 1280 × 800 captures from the game.

```sh
python3 tools/check.py --suite ignition_cue --phase-timeout 0 --jobs 1
python3 tools/check.py --suite ignition_cue --rendered --phase-timeout 0 --jobs 1
```

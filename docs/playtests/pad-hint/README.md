# Launch advice follows the clock

[M50-174 · #492](https://github.com/NightTrek/open-space-program/issues/492)

| Spire at 1× before | Spire at 1× after |
| --- | --- |
| ![The clock runs while the prompt still says to start it](before.png) | ![The strip keeps the throttle and staging advice](after.png) |
| **Swift at 1× before** | **Swift at 1× after** |
| ![The running clock still prompts the pilot to select 1×](swift-before.png) | ![The pilot sees power and pull-up instructions](swift-after.png) |

## Try it on the pad and runway

Start each check with a fresh Spire in Assembly. Select **Roll out**, then press **F3**. Read the line above **Pitch**.

1. Leave **Stage 0** untouched. With **Pause** highlighted, the line suggests **1×**. Click **1×** and watch T+ rise. The start prompt should disappear immediately. Try **5×**, **25×**, then **Pause**. T+ should stop and the throttle advice should remain. Repeat with Swift by choosing the aircraft icon before rollout. Look for power and pull-up advice.
2. Leave the interval at **10** and click **Advance**. T+ should reach ten seconds and pause automatically. The start prompt should stay gone.
3. Replace **150** beside **km orbit** with **0**. Click **Guide to orbit**, then **1×** and **Pause**. The positive altitude warning should remain.
4. Repeat the invalid request while still at zero. Click **Full**, then **Stage 0** once. The stage event should replace the warning. **Engine lit** appears below the speed buttons and clears on **1×**.

## Verify the change

On [the original build](https://github.com/NightTrek/open-space-program/commit/6f03ea02117a93cd0fdb153b39247658ac1775d4) with just the new test and suite file, 14 of 55 checks failed in both modes. The first was `PROGRAM.pad_hint.spire.speed1.note`. All 55 passed after the fix. The test checks the visible line and its tooltip, including speed changes before the first tick and a 0.125-second advance.

The four captures come from a separate 1280 × 800 X11 replay in Godot 4.7.2. It passed 44 of 48 checks before the fix and all 48 afterward. The initial paused view of each craft matched byte for byte.

```sh
python3 -B tools/check.py --suite pad_hint --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite pad_hint --jobs 1 --phase-timeout 0 --rendered
```

AI-assisted implementation, tests and playtest.

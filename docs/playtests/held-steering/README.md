# Saving while steering

[Watch the 28-second comparison](Open-Orbit-Steering.mp4) ·
[English captions](Open-Orbit-Steering.srt) ·
[Matched inputs and readings](steering-trace.csv)

Hold **W**, save, reload, then release **W**. On the
[earlier build](https://github.com/NightTrek/open-space-program/tree/d9bc91af65482d5a7f061c795f97d31b652fc058)
Spire still commands full pitch. On the
[merged build](https://github.com/NightTrek/open-space-program/tree/d01539d9fa8f48151a6717600ce8d2b8564a9826)
pitch returns to zero. Setting the same value with the slider still
saves full trim.

| Watch the pad at T+0 | Before | After |
| --- | --- | --- |
| Hold W and save. Live pitch stays +1.00. | 1.88 s · file +1.00 | 15.88 s · file 0.00 |
| Reload while holding W | 3.54 s · +1.00 | 17.54 s · 0.00 |
| Release W and open the detailed panel | [6.67 s · +1.00](pitch-before.png) | [20.67 s · 0.00](pitch-after.png) |
| Set the slider to +1.00, save, centre and reload | 12.21 s · +1.00 | 26.21 s · +1.00 |

## Repeat it

Use a disposable profile on each build. Saving replaces the active slot.

1. Roll out the stock Spire and stay paused on the pad. In the compact
   view, hold **W**. Press **Ctrl+S** and then **Ctrl+O** while holding W.
2. Release **W** and press **F3**. Read the **Pitch W / S** command at
   the bottom left. It reads +1.00 before the fix and +0.00 after it.
   The attitude gauge above reads +90.0° in both runs. Check that Spire
   is still selected and the clock is paused.
3. Click **Centre**. Drag **Pitch** fully right. Save with **Ctrl+S**,
   click **Centre** again, then reload with **Ctrl+O**. The full trim
   should return. The clock is still at tick zero.

The saved copy now applies the release while the live flight continues
to respond to the held key. Existing saves retain their stored values.

## Check the evidence

Godot 4.7.2 rendered both runs at 1280 × 800. The strip above the viewport
reports the flight command, the value read from the saved workshop and
the current input. The software pointer shows viewport events. The
recording plays 336 frames per run at 24 frames per second with no cuts.

The trace pairs frames from zero. At frame 45 only the saved pitch
diverges. At 85 each live pitch matches its saved value. At 183
**Centre** brings the two live commands together again. At 243 the two
saved commands agree. At 293 both sessions reload the same trim.

On the merged build, run the regression with and without graphics.

```sh
python3 tools/check.py --suite held_checkpoint --phase-timeout 0
python3 tools/check.py --suite held_checkpoint --rendered --phase-timeout 0
```

See the [five-flight timing comparison](timing.md) for measurements of
how long saving took with a held key, full slider trim and neutral controls.

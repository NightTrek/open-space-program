# Keep Guide in control through a held key

Keep holding a steering key as you choose **Guide**. Guidance stays on
when the key repeats and when you let go. To take over, press it again
or use another steering key.

![Spire still shows Vertical departure and offers Take manual control after W is released.](after.png)

## Try it on Spire

Choose **Roll out** and keep the 150 km target. Use either layout.

| View | Start guidance | Pause |
| --- | --- | --- |
| Compact | **Guide to 150 km** at lower right | Upper left |
| Detailed via **Panel F3** | **Guide to orbit** on the right | Bottom strip |

1. Hold **W**. Click Guide once, keep holding W and click **Pause**.
   You may lift off before you pause.
2. Release **W**. You should still see **Take manual control**.
   In the detailed view, check the mode at upper right and the last
   event above the sticks. Pitch alone can look the same during a handoff.
3. Press **W** again. This takes manual control immediately, even while
   paused. **Pitch W / S** should read +1.00, then +0.00 on release.

The same check applies to **A**, **S**, **D**, **Q** and **E**.
Each key has its own release. An unsuccessful Guide request leaves your
steering input intact.

## Compare delivery at tick zero

[Starting deck](start.png) · [Original release](before.png) · [Revised release](after.png)

These are full-size Godot captures at 1280 × 800. The delayed hold kept
the clock at tick zero. In the original, **Manual control** appeared
before W came up. In the revision the mode and the last event both
remain **Vertical departure**. The paused pitch value is still +1.00.
No steering keys are down.

| Input on the detailed deck | Original | Revised |
| --- | --- | --- |
| Hold W with repeat disabled | Guided | Guided |
| Release, press again in the same frame | Manual | Manual |
| Hold with timely, flagged repeats | Guided | Guided |
| Hold with delayed, unflagged repeats | Manual | Guided |

In the last row a private X11 driver sent one W down, clicked Guide and
Pause, then sent one W up. The test delayed dispatch before the first
press. The original hold lasted 1.801 s and the revised hold 1.813 s.
Godot saw 21 ordinary downs in frame 27, then eight flagged repeats and
one release in frame 28 on both runs. The game uses the release event.
It does not use a timer.

All four starting frames and the first three results matched pixel for
pixel. Only the delayed result differed, in the mode, altitude field,
action, event log, pitch value and slider. The
[trial notes](https://github.com/NightTrek/open-space-program/issues/297#issuecomment-8147559084)
describe the Linux setup. A physical keyboard or a different display can
deliver a different sequence.

## Repeat the input checks

From the project root with Godot 4.7.2, run the following commands.
The second needs a display.

```sh
python3 -B tools/check.py --suite guide_handoff --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite guide_handoff --rendered --jobs 1 --phase-timeout 0
```

The [fixture](../../../tests/sandbox/guide_handoff.gd) delivers the key
sequences directly to the production viewport in both modes. It checks
repeat, rejection, opposing keys, text editing, save shortcuts, releases
in Flight centre and fresh input without relying on a slow window. The X11
captures above come from the separate driver.

To see the original failure, put only the fixture and its
[registration](../../../tests/suites/sandbox/guide_handoff.json) in a
separate checkout of
[`9688e55e`](https://github.com/NightTrek/open-space-program/tree/9688e55e6b42fe8f99afdd37860d688924b3e317).
The first failure is `PROGRAM.guide_handoff.panel.repeat`.

This check starts Guide in the compact or detailed flight view. Starting
an order inside Departure or Descent and returning from another
application are separate input paths.

[Independent 26-second native recording and matched regression](independent.md) (ElaraDot).

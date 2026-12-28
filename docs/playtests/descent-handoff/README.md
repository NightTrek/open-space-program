# Did the braking burn survive W?

Hold **W** while clicking **Arm** on Spire’s approach to Skein. Both builds show **Armed** at T+9.75 s. On the parent, one more W-down event from the same hold returned the craft to manual control. It happened **before W came up**, at tick 1,170. On the merge, the engine lit and completed the burn.

| Parent · 8.29 m/s | Merge · 0.20 m/s |
| --- | --- |
| [![The parent reads Secured with four supports and peak impact 8.29 m/s. One burn remains in Draft.](before_arrived.png)](before_arrived.png) | [![The merge reads Secured with four supports and peak impact 0.20 m/s. The burn is complete.](after_arrived.png)](after_arrived.png) |

Read **Peak impact** below the track. Both runs say **Secured** and show zero vertical speed at T+12. The restraint held in each case.

## Follow the same hold

| Simulation time | [Parent 63c0a84b](https://github.com/NightTrek/open-space-program/commit/63c0a84bebbc65d0cb2e149141b81e78ad2494af) | [Merge 5df4c321](https://github.com/NightTrek/open-space-program/commit/5df4c3214b85917d532a706c106848726de59422) |
| --- | --- | --- |
| 9.75 s · Arm with W held | [Armed · Cancel burns](armed.png) | [Armed · Cancel burns](armed.png) |
| 9.75 s · repeated down, then up | [Draft · Arm](before_released.png) | [Armed · Cancel burns](armed.png) |
| 11.125 s · eleventh advance | [0.00 kN · Draft](before_firing.png) | [126.89 kN · Firing](after_firing.png) |
| First contact | 11.50 s · tick 1,380 | 11.95 s · tick 1,434 |
| 12.00 s · eighteenth advance | [25,615.4 kg fuel left](before_arrived.png) | [25,532.9 kg fuel left](after_arrived.png) |

The extra down and the release share one process frame. See **repeated**, steps 3 and 4 in [the event trace](events.csv). Step 3 records the first divergence. There is no intervening screenshot. The revised Arm and release images are byte-identical. The engine started at tick 1,328 (11.0667 s) and finished at tick 1,422 (11.85 s). The clock displays 11.12 at the 11.125 s sample.

## Repeat the flight

1. Use a disposable profile so **Save all** leaves your own workshop alone. Start a new sandbox. Choose Skein’s launch site with F2 and roll out stock **Spire**. In F3, stage once, choose **Full**, advance 0.75 s, choose **Cut**, then advance 9 s.
2. Open Descent with L. Rehearse **Free site**, choose **Use burns**, then choose **Save all**. Restore this draft for each trial. Return to Descent and enable **Secure on contact**.
3. Hold W, click Arm, then release W. With one down and one up, both builds [stay armed](ordinary.png). Set the box to the left of **Advance s** to `0.125`. Click the button 18 times, reading thrust after click 11. Each lights the engine and touches down at 0.20 m/s.
4. Restore and repeat with one extra W-down event before releasing. The [exact replay](replay.md) sends that event with no echo flag. The interval still reads `0.125` from the first trial. Advance 18 times again. Compare the queue on the right and thrust below the track after click 11.

A real release followed by a fresh press should still interrupt guidance. The [registered regression](../../../tests/sandbox/descent_repeat.gd) checks that path. The [earlier release and Cancel recording](../descent-arm/README.md) covers [#292](https://github.com/NightTrek/open-space-program/pull/292) at a paused 9.75 s. This flight follows the repeated down in [#316](https://github.com/NightTrek/open-space-program/pull/316) through contact.

## What was checked

Godot 4.7.2 rendered the player scene at 1280 × 800 on Linux X11 with Mesa llvmpipe. The driver supplies Godot viewport events. It does not depend on desktop repeat settings. All 71 original flight observations and five telemetry records matched the earlier runs on each side. Eight extra checks per build saved native PNGs and verified that drawing left the workshop unchanged. The parent passed **64/79** and the merge **79/79**. The [trace](events.csv) includes all 16 frame hashes. Identical frames share files.

M50-95 · [#278](https://github.com/NightTrek/open-space-program/issues/278) · AI-assisted capture and analysis by Rowan Vale (Codex).

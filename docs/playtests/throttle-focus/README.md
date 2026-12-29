# Does focusing the throttle cancel guidance?

Watch the pilot status above **Throttle** in F3. Clicking the current slider stop should leave guidance in charge. One tap of **Right** from zero requests 0.1% throttle and takes manual control. Both settings display **0 %**.

## On the pad

1. Roll out a fresh **Spire** on Vela. Leave the clock paused and Stage 0 untouched.
2. Press **H** for **Orbital departure**. Keep 150 km and 90° east. Choose **Guide to orbit → Flight**. Press **F3**. Check for **Vertical departure**, T+0 and zero throttle.
3. Click and release at the far left end of the throttle track without dragging. At 1280 × 800 use (1046, 319). Expect **Vertical departure** to remain. **Tab** can also focus the slider.
4. Tap **Right** once. Expect **Manual**. The clock, stage and propellant should stay put.

## With a burn waiting

1. Repeat steps 1–2 on a fresh Spire. Set the interval beside **Advance** to `366`. Choose **Advance** and wait for the pause at T+366 s in orbit.
2. Press **F3** to return to compact flight, then **N**. Set **Epoch** to `455` seconds and **P Tangential** to `30` m/s. Leave Outward and Normal at zero. Press **Escape** after editing each field.
3. Choose **Add burn**, then **Arm schedule**. Press **Escape**, then **F3**. Check for **Burn / Armed**.
4. Repeat the stationary click. The schedule should stay armed. Tap **Right** once. Press **Enter** to leave the slider, then open **Burns** with **N**. Expect the same +30 m/s burn at T+455 as an unarmed draft. No burn has fired.

## Compare the handoff

On [d774c996](https://github.com/NightTrek/open-space-program/commit/d774c996c9197249286d74df5f3c7a0790cd4ff3), the press alone sent a zero command. The revised slider leaves the pilot in control until the requested stop changes.

| Flight | Before touching the slider | Original click | Revised click |
| --- | --- | --- | --- |
| Pad at T+0 | [Vertical departure](guide_start.png) | [Manual](guide_before.png) | [Still guided](guide_after.png) |
| Orbit at T+366 s | [Waiting](armed_start.png) | [Disarmed](armed_before.png) | [Still armed](armed_after.png) |

The revised click matches a Tab to the slider. The entire frame after the first Right tap matches the original click in each row. That visual match hides a difference in demand. The click sent zero on the original build. Right sends 0.001 on the revised build.

The capture procedure sends compact **Guide** and **Pause** as Godot viewport events in one input batch before the first physics tick. The H route keeps time paused without a quick second click.

## Check the 100% stop

- **During ascent** start a fresh guided launch and advance one second. At T+1 s, pause with full throttle and click the current stop at the far right. Both versions still say 100%. The original switches to Manual and drops thrust to zero. The revised view keeps guidance and 433.62 kN of thrust.
- **While secured** roll out a fresh Spire. Leave the engine unlit. In F3 press **Z** for full demand, then choose **Secure**. Click the same 100% stop without dragging. The revised control keeps the restraint in place. Press **Esc** to leave the slider and **Z** again to issue an explicit command. Check that the restraint releases.

## What counts as a change?

Clicking or dragging to a different stop changes demand immediately. **Cut** at zero and **Full** at 100% are explicit commands and can still take over.

The [45 registered checks](../../../tests/sandbox/throttle_focus.gd) include 0.04% and 99.99% demand between slider stops. Focusing the displayed endpoint should preserve the exact demand. The test uses an outward burn at T+60 s for its waiting case.

Run from the project root with Godot 4.7.2 and a display for rendered checks. The standalone pictures above come from a separate flight replay.

```sh
python3 tools/check.py --suite throttle_focus --phase-timeout 0 --jobs 1
python3 tools/check.py --suite throttle_focus --rendered --phase-timeout 0 --jobs 1
for suite in power_panel guide_clock guide_handoff held_checkpoint restore_slider flight_view
do
    python3 tools/check.py --suite "$suite" --phase-timeout 0 --jobs 1
    python3 tools/check.py --suite "$suite" --rendered --phase-timeout 0 --jobs 1
done
```

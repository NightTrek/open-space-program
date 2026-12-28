# Review a transfer or plan one burn

**Review 2 burns** opens both maneuvers in a transfer to Skein. For Orra,
**Review 3 burns** also includes a correction. The separate **New single
burn at pin** button opens one new draft at the selected time.

| Paused Spire at T+420 s | [Before](https://github.com/NightTrek/open-space-program/tree/d01539d9fa8f48151a6717600ce8d2b8564a9826) | After |
| --- | --- | --- |
| Skein · departure and capture | [Original](before_skein.png) | [Two burns](after_skein.png) |
| Orra · departure, correction and capture | [Original](before_orra.png) | [Three burns](after_orra.png) |
| Skein · keyboard focus on Review | [Original](before_focus.png) | [Enter and Space](after_focus.png) |
| Orra · focus after canceling rehearsal | [Original](before_cancel.png) | [Cancellation notice](after_cancel.png) |

## Try it

1. Use the [stock Spire flight](../../16-atlas.md) to reach a 150 km
   parking orbit. Pause at T+420 s and open **M → Open atlas**. Target
   **Skein**, select **Transfer** and leave the capture altitude at
   120 km and earliest delay at 0 s.
2. Choose **Find transfer window**. From that button, press **Tab** three
   times. Focus passes through **Compare** and **Fly rehearsal** to
   **Review 2 burns**. Read the hint under the actions. Press **Enter**
   to open the planner. Avoid **Space** here. It resumes flight and clears
   the proposal.
3. Inspect the proposed maneuvers. Leave with **Esc**, then reopen Atlas.
   The proposal should still be available. Check that the flight clock,
   fuel and pending schedule are unchanged.
4. [Compare a route to Orra](../../25-interplanetary.md). Select row five,
   column four, choose **Prograde** and **Show on atlas**. Start **Fly
   rehearsal** and cancel it before completion. Move keyboard focus to
   **Review 3 burns**. The cancellation notice stays visible. The
   tooltip and accessibility description still explain the shortcuts.
5. Inspect the three burns, leave without applying them and return to Atlas.
   Enter **123** in **Delay** and press **Enter**. Press **N** with the
   pointer off the path. Check for one new burn at T+543 s.

Only **Use both burns** or **Use 3 burns** applies the proposed transfer
to the schedule. **Arm schedule** is a separate action.

## Repeat the checks

```sh
python3 tools/check.py --suite transfer_review --phase-timeout 0
python3 tools/check.py --suite transfer_review --rendered --phase-timeout 0
```

Godot 4.7.2 rendered the full 1280 × 800 viewport. The suite captures
the two estimates and the focus state after cancellation. The extra
Skein focus pair uses the same flight and the three Tab presses in step 2.
The checks compare times and all three velocity components in order.
They also cover busy and cleared proposals, focus styling and text fit.

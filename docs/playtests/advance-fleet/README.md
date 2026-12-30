# Check which orders fly when you advance to a pin

**Advance to pin** runs the live fleet on its current orders. An armed burn can fire while you advance. The Orra proposal clears. Adopting that route takes a separate choice in **Review 3 burns → Use 3 burns**, followed by **Arm schedule**.

## Read the warning before advancing

| Armed Spire at T+420 s | Earlier view | Updated view |
| --- | --- | --- |
| Orra arrival pin | [Inspect forecast](orra-before.png) | [Current orders and armed burns](orra-after.png) |
| Twelve seconds ahead | [Advance to pin](before.png) | [What happens to the proposal](after.png) |

Look just below the ruler. The left box reads **Live fleet · Current orders apply. Armed burns can fire.** The right box reads **Paused · Advance clears the proposal.** Both should fit on one line above the controls. Hover over **Advance to pin** for the full warning.

## Try three schedules

1. In a fresh workshop, choose **Spire** on **Vela** and **Roll out**. Press **F3** and then **H** to open **Orbital departure**. Keep **Height** at 150 km and **Bearing** at 90°. Choose **Guide to orbit** here. Stay paused, enter `420` beside **Play** and choose **Advance s** once. Wait for **Orbit established**, **T+ 00:07:00.00** and **Paused**. Press **Esc** and **Save all**. Restore this empty schedule for each repeat.
2. Leave the first flight empty. For the other two runs, open **Burns**, enter `431` in **Epoch** and `30` m/s in **P Tangential**. Leave Outward and Normal at zero. Press **Enter** in Tangential to add the burn. Leave the second run unarmed. Choose **Arm schedule** on the third. Return to **Flight**.
3. If the map is closed, choose **Map**. A restored flight can already be in map view. Choose **Open atlas → Transfer**. Select Orra, keep the capture altitude at 120 km and earliest delay at 0 s, then choose **Find transfer window**. Check **Proposal**, **PIN +124.85 d** and both warnings. **Leave Advance alone at this distant pin.**
4. Choose **Review 3 burns**. Press **Esc** without applying them and reopen the atlas. The proposal should remain. Set **Delay** to `12` and press **Enter**. Try `-1` and press **Enter** again. Look for **Enter 0 or more seconds** and a disabled **Advance to pin**.
5. Submit `12` again. Check **PIN +12.0 s** and both warnings. Hold **Advance to pin**. Read the flight clock at the top. It should stay at **00:07:00** until release, then stop at **00:07:12**. **PIN +12.0 s** still points ahead from the new time.

Look for **Live flight · Paused**. In [the armed run after release](armed.png), the chart shows **Schedule** and a single **Burn** near Vela. Choose **Back to flight**, press **N** and open **Results**. Expect **node-1 / live**, **431.00 s → 432.00 s** and positive **Propellant used**. The unarmed draft stays on the schedule without permission to fire. Both the draft and empty runs should coast with unchanged fuel.

## Try the keyboard separately

Repeat the armed run up to the valid 12 s pin. Tab to **Inspect event**, press **Enter**, then **Esc**. Focus should return to the picker with the same pin and clock. Tab until **Advance to pin** has the focus ring. Check both warnings and press **Enter** once. **Space** controls the clock. Expect the same seven-minute, twelve-second stop and live burn.

## Repeat the regression

The [registered test](../../../tests/astrodynamics/advance_fleet.gd) uses the pointer for Advance. Its setup pauses the guidance command on the same tick and advances to the same 420 s checkpoint. It checks the help and accessibility description, a single twelve-second request, the orders and fuel. Expect **200 checks** across the empty, draft and armed runs (70, 65 and 65). These include three row checks, one per run. Each checks one visible line per box and that both labels ignore pointer input. In atlas coordinates, the boxes start at (31, 638) and (547, 638) and measure 491 × 20 and 346 × 20 pixels. The rendered run adds three armed-flight captures for **203 checks**.

The separate keyboard replay uses Godot viewport events. Both replays advance from the twelve-second pin. They leave the distant arrival pin untouched. Screen reader speech and physical input devices still need a manual check.

```sh
python3 tools/check.py --suite advance_fleet --phase-timeout 0 --jobs 1
python3 tools/check.py --suite advance_fleet --rendered --phase-timeout 0 --jobs 1
```

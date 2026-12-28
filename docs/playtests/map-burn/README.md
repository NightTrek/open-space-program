# Plan a burn at a pinned time

On the [expanded orbit map](../orbital-view/README.md), pause a primary vehicle under manual control. Click a future point on its path or time ruler. The amber ring and **PINNED** reading show the selected delay. Choose **Plan burn** by mouse, or focus it and press Enter, Space or controller A.

![The amber pin and its matching ruler position on Plover’s orbit around Vela. Plan burn sits in the isolated host’s top strip.](map_burn_pin.png)

Check **Epoch** in the [burn planner](../../14-maneuvers.md). All three velocity changes start at zero. **Unapplied** means this proposal has left the schedule untouched. Edit the numbers and choose **Add burn** to schedule it. Arming is a separate command. Use **Flight** or Esc to return to the same pin and camera. Esc first leaves a focused text field.

![Plover’s burn planner showing the proposed flight epoch, three zero components, Unapplied, manual control and no scheduled burns.](map_burn_proposal.png)

## Which clock to use

The rehearsal launches at range time 137.25 s. At range time 149.28125 s the ship is 12.03125 s old. Its last solved position is at tick 1443 of a 120 Hz clock, T+12.025 s. The remainder of the current tick has yet to move the vehicle.

The pin in these pictures is 1847.938593018050824 s after that solved position. Its flight epoch is T+1859.963593018051 s. The action adds the full delay to the solved flight time. It never parses the rounded map caption or adds the launch offset. For comparison, opening the ordinary planner with **N** on this flight before choosing a draft offered T+72.03125 s.

## Hand off safely

**Pin again after the flight moves.** The time ruler measures a delay from the current orbit. If the clock advances, the chart can keep showing the same delay on a new forecast. **Plan burn** stays unavailable until you select a point again. Pause, then click the path or ruler. Even a second click at the same spot confirms a new time. Simply hovering or opening Burns and returning leaves the old pin expired.

To try this, pin a time and press **N** immediately. Advance 0.125 s in Burns, then press Esc. Check the hint on **Plan burn**. It should ask for a fresh pin. Click the same ruler position, choose **Plan burn** and check the new **Epoch**. You can also start the clock right after pinning, or pin a moving path and pause. Each route needs a fresh selection after the forecast advances.

**Review your draft on its original flight.** When a scheduled burn finishes, the map keeps a new proposal from replacing unfinished work. Return to the original vehicle and press **N** to reopen the [retained draft](../retain-burn/README.md). Check the time before applying any edit. Opening Burns on a different vehicle resets the editor. Saving the flight does not save unapplied text.

To try it, arm a 30 m/s burn for T+455 s. Start a new draft at T+580 s with `12.750` m/s, leave the desk and advance to T+476 s. Pin a future point. **Plan burn** should direct you to the existing draft. Press **N** and check that **Epoch** still reads `580` and **Tangential** still reads `12.750`. Repeat after visiting a second vehicle without opening Burns there. With no edit pending, the empty schedule should instead start a fresh proposal one minute ahead at T+536 s.

- If you solved a transfer before the burn flew, the numbers in Target survive. Solve again from the new position. The old transfer is no longer current.
- A hover, a point at or behind the clock and a missing trajectory cannot supply a burn. The hint shows the full positive time if rounding to milliseconds would display zero.
- Finish a held steering command or an active pilot order before using this action. A detached stage cannot own a schedule. An unarmed schedule stays intact while a new draft is reviewed.
- Returning to the same unchanged proposal shows **Burn** again and keeps the existing edit, forecast and Target fields. The range has one shared planner. When another flight has an unfinished edit, return to the flight named in the hint **before** opening **Burns** with **N**. Opening the planner for a different vehicle directly can discard the edit.
- To check this, open Target on Plover and type `345.250` in Departure. Press Esc twice, select Beacon House in Flights and pin a future time. **Plan burn** should stay disabled. Return to Plover, open **Burns** and check the original spelling. Try the same with Flight time or Forecast duration. Step carries across vehicles and can be edited without blocking a new draft.
- The map forecasts an unpowered coast. Existing maneuvers, thrust, drag and changes of gravity can put the vehicle elsewhere. Inspect the planner’s forecast and rehearse before arming.

## Host and verification

The action is opt-in. After mounting the expanded view, create a button with `preload("res://client/sandbox/orbit_plan/action.gd").new()` and call `button.mount(orbital_view, deck, area)` once. The button attaches as `PlanBurn` and uses the supplied logical rectangle. The host owns the layout and focus order. Call `button.refresh()` if the host needs an immediate update after changing the pin. Normal updates and activation check the live state. The action records the selected forecast before the deck advances the flight, including on the detailed chart. It leaves the chart, flight clock and planner commands under their existing owners.

The isolated test uses the real sandbox deck, a released orbital practice pair and a spare 169 × 38 area in the host’s top strip. These 1280 × 800 captures show that fixture. The production host chooses the final location. This component leaves the ordinary launch layout and the detailed chart unchanged.

Run each command again with `--rendered` on a display to inspect the captures.

```sh
python3 tools/check.py --suite orbital_view --phase-timeout 0 --jobs 1
python3 tools/check.py --suite maneuver_ui --phase-timeout 0 --jobs 1
python3 tools/check.py --suite map_burn --phase-timeout 0 --jobs 1
```

# Moving through Sensors and Flights

Use a fresh profile and leave Spire paused at the pad. The short line under a tab and the stripe on a row mark the selection. The amber outline shows where the next keyboard action will land.

## Inventory and burn order

1. Roll out Spire and open **Sensors**. Focus starts on **Heat and loads**. Press Tab for **Propellants**. Use Shift+Tab to retrace the same route.
2. Select **Propellants**. Tab visits the on-board total, Kite, Towline, Vacuum Δv and Close. There is only one page of motors. Selecting a motor shows its feeds. The inventory action disappears from the focus order.
3. Select **On board** and **Vacuum Δv**. Switch between the two propellant breakdowns. **All stores** returns to the inventory. On a controller, move down and up between the return action and the stage breakdown. Each press of A should travel one step.
4. Choose **Save** in the application header while the report is open. Tab should return to the selected tab. Shift+Tab from the header should reach **Close**. Press Escape to return to **Sensors** on the deck. Check the clock, throttle, stage and fuel.

![The selected total, return action and first stage in the paused Spire](stage.png)

## More than eight parts

In Assembly, start a new rocket. Fit one pod, eight Drum tanks and a Kite in that order. Name it `Orbital survey and recovery with a secondary payload`, roll out and open **Sensors**.

- On the first page, Tab from part 8 should skip the unavailable Previous action. Select Next. The first visible row gets focus.
- Select Kite. Tab should visit Previous, the recording action and Close. Returning to the first page should leave the selection on Kite. The second row on that page must not inherit Kite's stripe.

![The last two of ten parts. Kite is selected and Next is unavailable](last.png)

## Flight history

Open **Flights**. The second vehicle is selected. Its number, role and phase should remain visible. Hover over the row to read the complete title. Tab through the selectable log, copy and retirement actions, Close and the docking actions. Escape returns to **Flights** on the deck. Leave retirement unconfirmed.

![The full flight identity comes before the clipped long name. The focus ring surrounds the selected row](history.png)

## Repeat the checks

```sh
python3 tools/check.py --suite report_navigation --phase-timeout 0
python3 tools/check.py --suite report_navigation --rendered --phase-timeout 0
for suite in stage_fuels flyline_ui docking_day load_paths
do
  python3 tools/check.py --suite "$suite" --phase-timeout 0 || exit 1
done
```

The test constructs the ten-part design with the workshop model. It drives the application through pointer, keyboard and controller events, including an explicit mapping for A. Navigation checks compare full session snapshots. The header test uses a unique temporary save and removes it.

The three full-window captures show the report in the combined UI preview. The application header and the dimmed deck include separate changes under review. The report code is the same as on this branch.

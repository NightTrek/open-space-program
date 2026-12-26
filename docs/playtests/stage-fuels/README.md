# Read propellant by stage

Run `godot --path .` from the project root with Godot 4.7.2. Start with **Spire** at **Vela** in the **Vertical bay**.

## Workshop

1. Choose **Flight estimates → Vacuum Δv**. Spire has **25700.00 kg** usable and **0.00 kg** trapped. Usable mass feeds the projected burn. Trapped mass leaves at separation or stays aboard after the last burn.
2. Click **Stage 0 propellants** or press **Shift+Tab** from **Close**, then **Enter**. Check **5555.56 kg** of kerosene and **14444.44 kg** of oxygen under **Usable**. Hover over the stage’s usable mass to compare.
3. Choose **Next · Stage 1 propellants**. The upper stage uses **1583.33 kg** of kerosene and **4116.67 kg** of oxygen. Press **Space** on **Back to assumptions**, then **Esc** to close the sheet.

With a controller, press **D-pad Up** from **Close** in the workshop or **D-pad Down** from **All stores** in flight. Press **A** on the focused propellant button to advance one page.

## Paused flight

1. Choose **Roll out** and click **Stage 0** once. Leave the clock paused. Open **Sensors → Propellants → Vacuum Δv**.
2. From **All stores**, press **Tab**, then **Enter**. Check **Stage 0 · Now** against the workshop readings. Click **Next · Stage 1 propellants**.
3. Press **Shift+Tab**, then **Enter** to return to **All stores**. Check **25700.00 kg** on board and focus on **Vacuum Δv**. Press **Esc** to close the report. The clock should still read zero.
4. Click **Stage 1** once. Reopen the same report. Only **Stage 1 · Now** remains on the primary vehicle. Press **Esc**.

## Reproduce trapped mass

Return to **Assembly** and choose **New rocket**. Select **Wayfinder** and click **Place first part**. Use **Below** and **Attach part** to add these parts in order, leaving all tanks full.

1. Leave **Stage** at **0**. Attach Hydrogen 225, then Oxygen 225.
2. Attach Sundew 225, then Flume 225. Set **Stage** to **1** before attaching each one.
3. Set **Stage** back to **0**. Attach Methane 320, Oxygen 320 and Juniper 320 in order.

Open **Flight estimates → Vacuum Δv** and choose **Stage 0 propellants**. Compare both pages.

| Stage | Propellant | Usable | Trapped |
|---|---|---:|---:|
| 0 | Methane | 6750.00 kg | 0.00 kg |
| 0 | Oxygen | 21600.00 kg | 4695.65 kg |
| 1 | Hydrogen | 217.39 kg | 782.61 kg |
| 1 | Oxygen | 1304.35 kg | 0.00 kg |

## Edge cases

- An empty bay or a Wayfinder with only a Kite has no breakdown button. With a full Drum between them, isolate Kite using **Adjust → Part active**. All **5700.00 kg** are trapped and there is no stage to inspect.
- For four propellants on stage 0, build Wayfinder → Ethanol 160 → Propane 160 → Oxygen 160 → Nitrous oxide 160 → Kite. Choose **More** to see **5400.00 kg** of trapped nitrous oxide.
- In a long workshop list, use **Page Up**, **Page Down**, **Home**, **End** or the wheel. The detail title stays on the selected stage as the rows scroll.

Run `python3 tools/check.py --suite stage_fuels --phase-timeout 0` for the [fixtures and input checks](../../../tests/drafting/stage_fuels.gd).

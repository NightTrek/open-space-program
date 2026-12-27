# Read propellant by stage

Run `godot --path .` from the project root with Godot 4.7.2. Start with **Spire** at **Vela** in the **Vertical bay**. The screenshots show an integrated preview.

## Workshop

1. Choose **Flight estimates → Vacuum Δv**. On **Stage performance**, check **25700.00 kg** usable and **0.00 kg** trapped. Usable propellant feeds the projected burn. Trapped propellant leaves at separation or stays aboard after the last burn.
2. Click **Stage 0 propellants**. From **Close**, you can instead press **Shift+Tab**, then **Enter**, or tap **D-pad Up**, then **A**.
3. Check **Stage 0 · 1 of 2**. The **Usable** column should show **5555.56 kg** of kerosene and **14444.44 kg** of oxygen. Hover over **20000.00** under **Usable kg** in the stage list. Its tooltip should show both amounts.
4. Move the pointer to **Next · Stage 1 propellants** and wait. No popup should cover the button or readings. The heading still identifies stage 0. Click once to see **Stage 1 · 2 of 2** with **1583.33 kg** of kerosene and **4116.67 kg** of oxygen.
5. Press **Space** on **Back to assumptions**, then **Esc** to close the sheet.

![Workshop stage 1 breakdown with usable kerosene and oxygen beside the trapped amounts](workshop.png)

## Paused flight

1. Choose **Roll out** and click **Stage 0** once. Leave the clock paused. Open **Sensors → Propellants → Vacuum Δv**.
2. From **‹ All stores**, press **Tab**, then **Enter**, or tap **D-pad Down**, then **A**. Compare **Stage 0 · Now · 1 of 2** with the workshop readings. Hover over **20000.00** and then **Next · Stage 1 propellants**. Only the number should bring up the individual amounts.
3. Press **Enter** or tap **A** once to see stage 1. Press **Shift+Tab**, then **Enter** to return to **All stores**. The inventory should show **25700.00 kg** on board, with **Vacuum Δv** focused. Press **Esc** to close the report. The clock should still read zero.
4. Click **Stage 1** once. Reopen **Sensors → Propellants → Vacuum Δv** and choose **Stage 1 propellants**. Only **Stage 1 · Now** remains on the primary vehicle. Press **Esc**.

![Paused Spire flight showing stage 0 marked Now, its two usable propellants and the button for stage 1](flight.png)

## Reproduce trapped mass

Return to **Assembly** and choose **New rocket**. Select **Wayfinder** and click **Place first part**. Use **Below** and **Attach part** to add these parts in order, leaving all tanks full.

1. Leave **Stage** at **0**. Attach Hydrogen 225, then Oxygen 225.
2. Attach Sundew 225, then Flume 225. Set **Stage** to **1** before attaching each one.
3. Set **Stage** back to **0**. Attach Methane 320, Oxygen 320 and Juniper 320 in order.

Open **Flight estimates → Vacuum Δv** and choose **Stage 0 propellants**. Hover over **4695.65** under **Trapped kg** to check that the entire amount is oxygen. Compare both pages.

| Stage | Propellant | Usable | Trapped |
|---|---|---:|---:|
| 0 | Methane | 6750.00 kg | 0.00 kg |
| 0 | Oxygen | 21600.00 kg | 4695.65 kg |
| 1 | Hydrogen | 217.39 kg | 782.61 kg |
| 1 | Oxygen | 1304.35 kg | 0.00 kg |

## Other designs

Start a **New rocket** for each check. After building it, open **Flight estimates → Vacuum Δv**.

- **No fuel.** Build Wayfinder → Kite. Both views omit **Stage 0 propellants**. In **Stage performance**, **Shift+Tab** from **Close** reaches **Inspect motors and feeds**. Press **Esc**, roll out and open **Sensors → Propellants → Vacuum Δv** without staging. Check **0.00 kg** usable. From **‹ All stores**, **Tab**, **Down** or **D-pad Down** goes straight to **Close**. Pressing **Enter** on **‹ All stores** returns focus to **Vacuum Δv**.
- **Isolated motor.** Build Wayfinder → Drum → Kite. Select Kite and choose **Adjust → Part active** to isolate it. All **5700.00 kg** are trapped and there is no stage to inspect.
- **Four propellants.** Build Wayfinder → Ethanol 160 → Propane 160 → Oxygen 160 → Nitrous oxide 160 → Kite. Open **Stage 0 propellants**, then **More · Stage 0 propellants** to see **5400.00 kg** of trapped nitrous oxide.

## Automated checks

Run `python3 tools/check.py --suite stage_fuels --phase-timeout 0`. The [suite](../../../tests/drafting/stage_fuels.gd) visits seven stages and checks that stage 12 details stay visible while **Home**, the wheel and **End** scroll the list. A separate two-stage test encodes and restores a design in memory, then checks that the button and **Stage 9007199254740991 · 2 of 2** heading fit.

# Check the workshop forecasts

Run `godot --path .` from the project root using Godot 4.7.2. Start in the **Vertical bay** with **Spire** at **Vela**.

## Compare Spire’s two motors

1. Open **Flight estimates**, expand **Balance & geometry** and choose **Propellants**.
2. The **Propellant forecast** starts on **Towline #7**, event 0, **1 of 2**. At full throttle the first cutoff is **133.33 s**.
3. Tab to **Next** and press **Enter**. Check **Kite #4**, event 1, **2 of 2**, with a first cutoff of **190.00 s**. Focus moves to **Previous**. Press **Enter** again to return to Towline.

![Spire’s Towline forecast shows kerosene and oxygen flow with Next focused on motor 1 of 2.](spire.png)

4. Choose **‹ Flight estimates**. The geometry readings stay expanded and focus returns to **Propellants**.
5. Press **Tab**, then **Enter** to open **Vacuum Δv**. Under **Stage performance**, check **8860 m/s** total, **25700.00 kg** usable and **0.00 kg** trapped. Stage 1 contributes **5403 m/s**.
6. **Inspect motors and feeds** opens the motor forecast again. **Close** returns to the workshop.

## Isolate an engine

Choose **New rocket**. Place **Wayfinder**, then attach **Drum** and **Kite** below it in that order. Leave the tank full. With Kite selected, open **Adjust** and click **Part active** so it reads **Part isolated**.

In **Flight estimates → Propellants**, check for **Engine isolated** and no paging buttons. Return through **‹ Flight estimates** and open **Vacuum Δv**. All **5700.00 kg** should be trapped.

## Read all seven stages

The [test fixture](../../../tests/drafting/forecast_menu.gd) builds a fresh Wayfinder with seven Kite engines and no tanks. To repeat it manually, choose **New rocket**, place Wayfinder and attach each Kite **Below** the last part. Set **Stage** to **0, 2, 4, 6, 8, 10, 12** in turn before clicking **Attach part**.

1. In **Flight estimates**, choose **Next**, advance the warning once and expand **Balance & geometry**. Note the warning and the events **6, 8, 10**.
2. Open **Vacuum Δv**. Use **Page Down** and **Page Up** to read all seven rows in both directions. Scroll the wheel over the rows, then continue with the keys. **Home** shows stages 0 and 2. **End** shows 10 and 12.
3. Choose **‹ Flight estimates**. Check that the warning, events and expanded geometry are unchanged. Repeat the return check after switching motors in **Propellants**.

![Stage performance shows stages 10 and 12. Hovering over the Page Up and Page Down hint explains Home and End.](stages.png)

## Reproduce the checks

```sh
python3 tools/check.py --suite forecast_menu --phase-timeout 0
python3 tools/check.py --suite estimate_menu --phase-timeout 0
python3 tools/check.py --suite forecast_menu --rendered --phase-timeout 0
```

The last command needs a display. Look in `reports/rendered-forecast_menu.images/` for `forecast_spire.png`, `forecast_upper.png`, `forecast_vacuum.png` and `forecast_last_stages.png`.

The images show the 1280 × 800 Linux preview with [Flight estimates](https://github.com/NightTrek/open-space-program/pull/118), the [shared palette](https://github.com/NightTrek/open-space-program/pull/95) and the [workshop layout](https://github.com/NightTrek/open-space-program/pull/107). The top bar uses the earlier [Flight centre](https://github.com/NightTrek/open-space-program/pull/108) revision `2b23ae2`. The stage image includes the tooltip so the two shortcuts are visible.

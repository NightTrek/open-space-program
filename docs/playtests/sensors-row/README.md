# Move along the Sensors header

[M50-165 · #473](https://github.com/NightTrek/open-space-program/issues/473) · Godot 4.7.2 · 1280 × 800

A green underline marks the selected page. An amber outline marks the control that will respond to Enter or controller A. Moving the outline should leave the page and selected part alone.

## Left from Heat and loads

Fly a fresh Spire and leave the clock paused. Press **F3**, Tab to **Sensors** and press Enter. With the outline on **Heat and loads**, press **←** once. Look directly to the left for **Load paths**.

![Sensors opens on Heat and loads with the first part selected](heat.png)

| Before | With the fix |
| --- | --- |
| ![Left moved the outline to Close, to the right of the starting point](left-before.png) | ![The outline moves to Load paths while Heat and loads stays selected](left-after.png) |

The first press used to move the focus centre from x742.5 to x1062, 319.5 pixels to the right. It now lands at x566. Press **Escape** to return to Sensors in the flight controls.

## Right from Propellants

Reopen Sensors. Move right and press **A** on **Propellants**. The **Load paths** action disappears. Move right once more. The next visible action is **Close**.

![The Propellants page with the outline and selected underline on the same tab](propellants.png)

| Before | With the fix |
| --- | --- |
| ![The second right press moved down to the first inventory row](right-before.png) | ![Close has focus and the inventory stays selected](right-after.png) |

**Left** and **Right** wrap between the ends of the visible header. **Tab**, **Shift+Tab**, **Up** and **Down** still follow the full report order. Select **On board**, then open **Stages and trapped mass**. The two columns on the stage card keep their own navigation.

## Open the selected part

On a fresh Spire, open Sensors and click **#2 Veil 400**. Press **Shift+Tab** four times to pass the first row, Load paths and Propellants and reach Heat and loads. Press **D-pad Left** and then **A**.

| Before | With the fix |
| --- | --- |
| ![A operated Close and returned straight to flight](activation-before.png) | ![Load paths opens on part 2, Veil 400, with the connection to part 1 visible](activation-after.png) |

The selected row, part picker and highlighted connection should agree. Press **Escape** to leave Load paths. The flight should remain at T+0 with the same stage available.

![Spire in the detailed flight view after leaving Load paths](return.png)

There was a separate activation problem. **Tab** twice from Heat and loads could reach Load paths even on the old build. If controller A had no binding to `ui_accept`, the action did nothing. Load paths now uses the existing report navigation handler. A mapped press still goes through Godot. A separate replay checked one activation and one request for the selected part, with no flight commands.

## Repeat the regression

```sh
python3 -B tools/check.py --suite report_navigation --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite report_navigation --jobs 1 --phase-timeout 0 --rendered
```

On [88a1584a](https://github.com/NightTrek/open-space-program/commit/88a1584ab2260808ccbb6d0a5f6b1098fed9f724), the new checks exposed 15 failures in each mode, starting with `PROGRAM.header.keys.heat.Loads.left`. Changing the neighbors alone left two failures, starting with `PROGRAM.structure.tab_a.once`. The complete change passed 136 headless and 139 rendered checks. The three existing suite captures stayed byte-identical.

The nine images here are unedited game frames from separate X11 replays. Those runs injected controller and keyboard events. They used no physical controller. Escape was the return key from Load paths.

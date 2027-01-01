# Move along the Sensors header

[M50-165 · #473](https://github.com/NightTrek/open-space-program/issues/473) · Godot 4.7.2 · 1280 × 800

In the Sensors header, the amber outline shows where Enter or controller A will act. A green underline marks the selected page. A green bar marks the selected part. Moving the outline should leave both selections alone.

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

**Left** and **Right** wrap between the ends of the visible header. **Tab** and **Shift+Tab** still move through the whole report. On a fresh Spire, **On board** starts selected. Tab to **Vacuum Δv** and press Enter to open **Stages and trapped mass**. Use **All stores** to go back. The stage card keeps its own arrow-key navigation.

## Open the selected part

On a fresh Spire, open Sensors and click **#2 Veil 400**. Press **Shift+Tab** four times to pass the first row, Load paths and Propellants and reach Heat and loads. Press **D-pad Left** and then **A**.

| Before | With the fix |
| --- | --- |
| ![A operated Close and returned straight to flight](activation-before.png) | ![Load paths opens on part 2, Veil 400, with the connection to part 1 visible](activation-after.png) |

The selected row, part picker and highlighted connection should agree. Press **Escape** to leave Load paths. The flight should remain at T+0 with the same stage available.

![Spire in the detailed flight view after leaving Load paths](return.png)

There was a separate activation problem. **Tab** twice from Heat and loads could reach Load paths even on the old build. If controller A had no binding to `ui_accept`, the action did nothing. Load paths now uses the existing report navigation handler. A mapped press still goes through Godot. A separate replay checked one activation and one request for the selected part, with no flight commands.

## Keep a held row press on its original part

1. Open Sensors on a paused Spire. Starting at **Heat and loads**, press Tab four times to reach **#2 Veil 400**.
2. With A unbound from `ui_accept`, press and hold **A** on Veil. The green selection moves to part 2. Press D-pad Up twice to focus **Load paths**.
3. Deliver another A-down from that same controller before releasing it. The test below uses Godot's input parser to reproduce this edge. The green selection and the amber focus ring should stay in place.
4. Release A. A fresh tap should open Load paths once for **#2 Veil 400**. A second controller can select independently.

| Selecting Veil | After moving up twice and repeating A |
| --- | --- |
| ![Veil is selected on the second row](held-selection.png) | ![The outline stays on Load paths and Veil remains selected](held-focus.png) |

On the previous revision the duplicate already showed [Load paths for part 2](activation-after.png). On the fixed build the frame before and after the duplicate is identical. The fresh tap produces that same Load paths image. The separate X11 replay went from 25/27 to 27/27. The session, stage and clock stayed unchanged.

## Return from the flight header

1. With a paused Spire, open Sensors and hold **A** on **Heat and loads**. Use the raw controller path with A unbound from `ui_accept`.
2. Click **Flight range** while still holding A. Release A there. The report should stay open.
3. Press D-pad Down twice. The amber outline reaches **Propellants**. The green underline stays under **Heat and loads**.
4. Tap A once. The underline should follow the outline. Look for **Propellant on board** and the two resource bars.

| First tap before | First tap after |
| --- | --- |
| ![Propellants has focus while Heat and loads still displays Wayfinder](tap-before.png) | ![Propellants is selected and the fuel and oxygen quantities are visible](tap-after.png) |

A second tap used to hide this problem. The separate X11 replay checks the first tap before trying again. The earlier release and a fresh tap from a second controller also work. These frames use the same launch and controller changes that landed in [661561e0](https://github.com/NightTrek/open-space-program/commit/661561e0c04faa918ac9a7532eaf4a9cca779705). They cover returning to an open report. Repeated presses after closing it are a separate case.

## Repeat the regression

```sh
python3 -B tools/check.py --suite report_navigation --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite report_navigation --jobs 1 --phase-timeout 0 --rendered
```

The current suite has 162 headless and 165 rendered checks. To reproduce the missed tap, start from [9c31f3c3](https://github.com/NightTrek/open-space-program/commit/9c31f3c313d152bd2dadcb75e20ae950a80fe0b6) and apply only the two updated report navigation test files. Only `PROGRAM.header.fresh` fails in each mode. Apply the change to `client/sandbox/navigation.gd` and repeat. The separate replay with the integrated controls went from 52/53 to 53/53.

For the earlier 153 headless and 156 rendered checks, start from [3a6dc343](https://github.com/NightTrek/open-space-program/commit/3a6dc3431d35280a844270e8784bc867a7f92ce0), bring in main at `6f03ea02` and apply just `tests/flightline/report_navigation.gd` and `tests/suites/range/report_navigation.json` from `9c31f3c3` to reproduce the two failures in each mode. The first is `PROGRAM.structure.held.repeat`. Apply the accompanying change in `report.gd` and repeat.

With the earlier suite from `3a6dc343` on [88a1584a](https://github.com/NightTrek/open-space-program/commit/88a1584ab2260808ccbb6d0a5f6b1098fed9f724), the header checks exposed 15 failures in each mode, starting with `PROGRAM.header.keys.heat.Loads.left`. Changing the neighbors alone left two failures, starting with `PROGRAM.structure.tab_a.once`. Before the held-row cases, the change passed 136 headless and 139 rendered checks. The three existing suite captures stayed byte-identical.

The thirteen images here are unedited game frames from separate X11 replays. Those runs injected controller and keyboard events. They used no physical controller. Escape was the return key from Load paths.

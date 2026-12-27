# Stage events beside the vehicle

Read the draft’s amber stage numbers from top to bottom. **First** marks the lowest number with an enabled action. The bell and flame mean **Fire**. The split flanges and arrows mean **Drop**. A diagonal stroke marks a part that is **Off**. You can still select it for editing.

The mint pointer marks the selected part. The white outline follows keyboard focus. Hover over a tile or focus it to see the stage number, action, part name and installed ID. For enabled actions, the last line says **First** or names the preceding active stage. It also gives a count when multiple actions share the stage. The button’s accessible name includes the same details. Click or press Enter to request the part in **Stages**.

## Read the strip

[The test](../../../tests/stage_strip.gd) mounts the component in the sandbox Workshop and switches **Axes** off to clear the corner. These 1280 × 800 captures come from that scene. The strip draws its own hardware symbols in [tile.gd](../../../client/sandbox/stage_strip/tile.gd).

![Spire with First above stage 00 and Towline selected](stage_strip_spire.png)

On Spire, **Towline #7** fires first at **00**. With that tile focused, press Tab to reach Kite #4 and Down to inspect Fallow 160 #5. Shift+Tab moves back.

![The white outline surrounds Fallow 160 while the mint pointer stays on Towline](stage_strip_focus.png)

**After 00 · 2 together** means that Kite fires and Fallow 160 releases in the same stage, **01**. Moving focus leaves #7 selected.

![Five motors at 00, a crossed-out Kite at 01 and the selected release at 37](stage_strip_busy.png)

Four Sprit boosters, #8 through #11, join Towline at **00**. Inspect any of those five motors to see **First · 5 together**. The hover card shows why the sequence skips **01**. Kite is **Off**, so the selected release at **37** reads **After 00** when you inspect it. The inspector shows the first five actions on this page and the selected part’s stage in the entry field.

## Connect the assembly floor

- Instantiate [strip.gd](../../../client/sandbox/stage_strip/strip.gd) as a 66 × 476 Control at the lower right of the vehicle view, above the camera surface and below modal overlays. Leave room on the left for the card and keep the axis guide clear. Unused space above short stacks passes pointer input to the view.
- Call `present(library.bench)` with the live Plan after loading, changing bay, editing, selecting, undoing or redoing. The strip lists the same installed motors and release joints as the [inspector](../../../client/drafting/inspector.gd). It sorts by stage, then installed ID. Unused numbers have no rows. A design without stage events leaves the strip empty. If every event is off, all tiles remain and **First** disappears.
- Connect `selected(part_id: int)` to the host’s selection handler. Resolve the installed ID on the current bench, select the part, open the inspector’s **Stages** tab and refresh the strip. Only the host changes selection. All edits stay in the inspector. Hover and focus leave the draft unchanged.

The strip describes the inspector’s plan. Flight determines which joints can separate and which motors remain attached after each release.

For a manual check after integration, select Towline #7 on Spire. Enter `2` under **Stage number for selection** and press **Apply**. The pointer should stay on #7, **First** should move to **01** and #7 should say **After 01**. Choose **Undo** to restore **First** to **00**.

## Reproduce

Use Godot 4.7.2 stable. Run the last command with a display.

```sh
python3 tools/verify.py --suite assembly_day --phase-timeout 0 --jobs 1
python3 tools/verify.py --suite drafting_ui --phase-timeout 0 --jobs 1
python3 tools/check.py --suite assembly_fit --phase-timeout 0 --jobs 1
python3 tools/check.py --suite stage_strip --phase-timeout 0 --jobs 1
python3 tools/check.py --suite stage_strip --phase-timeout 0 --jobs 1 --rendered
```

The clean `assembly_day` baseline passed 122 checks on `9aa3feb`. The original test first failed at `STAGE_STRIP.component` because the strip was absent. The first version passed 61 checks headless and 63 with two captures.

On `ca96f2c`, the expanded suite exposed 13 failures in 83 checks. The first was `STAGE_STRIP.spire.first`, which found no marker for **00**. The revised strip passed 83 checks headless. The rendered run passed 86 checks, including all three captures above.

The suite compares the strip with the inspector and checks that mouse and keyboard requests preserve the draft. It covers a blank design, a pod without stage events, Swift and two 21-event lists.

- In the first list, scrolling leaves the camera still. Home and End reach the first and last tiles. Tab visits every event. The stage number `9223372036854775807` wraps in its heading and appears in full on the card.
- In the second, only the release at that highest number is active. End focuses it. Enabling Kite at **37** moves **First** there while the release stays in view with **After 37**. Undo restores the original order. Disabling the release removes **First** and keeps the **Off** card visible.

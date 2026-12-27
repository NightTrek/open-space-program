# Stage events beside the vehicle

Read the stages from top to bottom. Each amber number starts a group. Enabled events in that group happen together. The bell and flame mean **Fire**. The split flanges and arrows mean **Drop**. A diagonal stroke marks an event that is **Off**. It remains available for editing.

The mint pointer marks the installed part selected in the draft. The white outline follows keyboard focus. Point at a tile or move focus to it to read the full stage number, operation, part name and installed ID. Click or press Enter to request the part in **Stages**.

## Read the two examples

These 1280 × 800 captures show the test mounting the component in the sandbox Workshop. It switches **Axes** off with the existing button to leave the corner clear. The strip draws its own hardware symbols in `tile.gd`.

![Spire with Towline selected in stage 00 and a motor and joint together in stage 01](stage_strip_spire.png)

On Spire, **00** contains Towline #7. **01** contains Kite #4 and Fallow 160 #5. Tab from #7 to #4 and press Down to inspect #5. The pointer stays on #7 until the host handles a new selection. Shift+Tab moves back.

![Four added motors under 00, a crossed-out Kite under 01 and the selected release under 37](stage_strip_busy.png)

Four Sprit boosters join Towline at **00**. Their installed IDs run from #8 through #11. The pointer marks Fallow 160 #5 at **37** while the hover readout describes Kite #4 at **01**. The strip leaves out unused stage numbers. The inspector shows the first five events on its current page and the selected part’s stage in the entry field.

## Connect the assembly floor

- Instantiate `res://client/sandbox/stage_strip/strip.gd` as a 66 × 476 Control. Anchor it inside the lower right of the vehicle view, above the camera surface and below modal overlays. Leave room to the left for the readout and keep the axis guide clear. Unused space above short stacks passes pointer input to the view.
- Call `present(library.bench)` with the live Plan after loading, changing bay, editing, selecting, undoing or redoing. The strip reads installed motors and release joints in the same order as the inspector. It groups them by ascending stage, then sorts by installed ID. Blank designs and parts without stage events leave the strip empty.
- Connect `selected(part_id: int)` to the host’s selection handler. Resolve that installed ID on the current bench, present the selection, open the inspector’s **Stages** tab and refresh the strip. Only the host changes the selection. All edits stay in the existing inspector.

## Reproduce

Use Godot 4.7.2 stable. Run the last command with a display.

```sh
python3 tools/verify.py --suite assembly_day --phase-timeout 0 --jobs 1
python3 tools/verify.py --suite drafting_ui --phase-timeout 0 --jobs 1
python3 tools/check.py --suite assembly_fit --phase-timeout 0 --jobs 1
python3 tools/check.py --suite stage_strip --phase-timeout 0 --jobs 1
python3 tools/check.py --suite stage_strip --phase-timeout 0 --jobs 1 --rendered
```

The clean `assembly_day` baseline passed 122 checks on `9aa3feb`. With the client unchanged, the new suite first failed at `STAGE_STRIP.component` because the strip was absent. The component passed 61 checks headless and 63 with the two screenshots. The keyboard checks run separately from those pictures.

The regression compares the visible list with the inspector, tests click and keyboard requests against unchanged draft snapshots, then checks a reorder and undo. It also covers a blank design, a pod without stage events and Swift.

The long-list fixture has 21 events. Wheel input scrolls the strip without moving the camera. Home and End reach the first and last tiles, and Tab visits every installed event. The largest stage, `9223372036854775807`, wraps across lines in the narrow heading and appears in full in the readout.

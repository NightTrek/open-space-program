# Assembly floor

Open the game in a fresh profile. Spire is already on the stand in the vertical bay. Its name, launch site and **Roll out** control share the top edge. The vehicle, connectors and turntable use the same camera and draft as **Engineering**. Press **F2** to move between the two views.

[![The seven-part Spire rocket on the turntable with its parts tray on the left and two firing groups on the right](assembly_open.png)](assembly_open.png)

## Build from a blank stand

**New vehicle** keeps a changed vehicle in the library if it has installed parts. To keep an empty draft, open **Engineering** and choose **Save design** first. **Ctrl+S** writes the workshop and its library to disk.

1. Choose **New vehicle** (the page with a plus, **Ctrl+N**). Edit the name in the middle of the toolbar and press **Enter**. The [empty vertical bay](assembly_empty.png) offers eight capsules. Switch to the [aircraft bay](assembly_plane.png) and start a new design there to see [seven cockpits](assembly_cockpits.png).
2. Choose the first capsule in the vertical bay. Check the [preview](assembly_capsule.png) and press **Esc** to cancel. Choose it again and confirm the placement at the bottom of the bay. The bay label reads **Preview only** until placement is confirmed or cancelled. Only installed parts fly.
3. To start with other hardware, use **Browse all 504 parts**, a category or **Ctrl+F**. [The full catalogue](assembly_place.png) also supports starting a vehicle. The full first page returns after the first suggested part is installed. An explicit search stays in place during that installation. When you switch back to a blank vehicle in the other bay, the tray clears the search and shows the matching starter parts again.
4. Search for `drum`. Hover or [focus the model](assembly_focus.png) to read its name and ratings. Press **Menu** or **Shift+F10** on the focused part for [full specifications](assembly_details.png). Close the sheet, choose the capsule’s lower connector and drag the tank onto it. Check the joint and use Undo and Redo.

### Place the first part with the keyboard

On a blank stand, press **Ctrl+F**, then **Down**. Move through the models with the arrow keys or press **End** to reach the last suggestion. Press **Enter** to preview a model. When the placement is valid, press **Tab** once to reach the placement button and **Enter** to install the part.

The full catalogue opens on its first page. If the installed model appears there, it keeps focus. Otherwise focus moves to the first tile, Wayfinder. Try installing the last suggestion in each bay and verify the chosen part on the stand.

From the placement button, **Shift+Tab** goes back to the chosen model. **Tab** takes you through Cancel and on to the next model, or to **Browse all** after the last suggestion. Press **Esc** to dismiss the preview. When you cancel from the placement controls, focus goes back to the chosen model.

## Check a placement and the firing order

- On Spire, select the Cask tank. Search for `sprit`, choose a result and pick the starboard connector. [Mirror](assembly_mirror.png) previews a pair. Pick **Radial** and try zero copies. A [placement warning](assembly_count.png) explains the problem while the nozzle and controls stay visible. **Check placement** is disabled and its accessible description explains why. Set two copies. The warning should clear. Attach and undo once. Both copies should disappear.
- For a radial pattern larger than the preview, use **Tab** from the chosen tile and **Enter** to open the full pattern review. Press **Esc**. Focus returns to the chosen tile, the preview stays open and the installed vehicle stays unchanged.
- Hover or focus [Towline on the right edge](assembly_stages.png). **First** marks the group that fires first. Lower stage numbers fire first and items with the same number act together. Choose Towline to open [Stages](assembly_sequence.png) with that engine selected. Choosing a stage event cancels a pending placement.
- Use **−** or **+** for an immediate change, or enter a stage number and choose **Apply**. **Earlier** and **Later** page through the list. Move Towline from 00 to 02 and return with **F2**. Stage 01 should now read **First**. Undo to restore 00.

## Go deeper

| From the floor | What to check |
| --- | --- |
| [Engineering](assembly_desk.png) | Inspect attachments, adjust parts or edit stages. Change the name, return to the floor and undo the change there. |
| [Library](assembly_library.png) | Browse designs. Try scrolling near the edge of the sheet. The camera should stay still. |
| [Assemblies](assembly_collection.png) | Scroll at the very bottom of the sheet. The camera should stay still. Close the sheet and check that scrolling over the stand zooms again. |
| [Flight estimates](assembly_estimates.png) | Use the chart under the tray for the vehicle budget. |
| [Load paths](assembly_loads.png) | Follow the connections from the estimates sheet. |
| [Launch site](assembly_site.png) | Pick a site. Its name should replace the previous one in the toolbar. |

Use **Ctrl+S** to save the workshop, including both bays and flights. **Ctrl+O** restores the last saved workshop and replaces unsaved changes. **F1** opens Flight centre. On a flight-ready design use **Roll out**, then return from the range to continue building. The workshop and its history belong to the session in both views.

## Repeat the checks

Run from the repository root with Godot 4.7.2 on the path. The rendered run needs a display. These pictures come directly from that run at 1280 × 800.

```sh
python3 tools/check.py --suite assembly_floor --phase-timeout 0 --jobs 1
python3 tools/check.py --suite assembly_floor --phase-timeout 0 --jobs 1 --rendered
python3 tools/check.py --suite parts_tray --phase-timeout 0 --jobs 1
python3 tools/check.py --suite parts_tray --phase-timeout 0 --jobs 1 --rendered
python3 tools/check.py --suite assembly_day --phase-timeout 0 --jobs 1
python3 tools/check.py --suite sandbox_day --phase-timeout 0 --jobs 1
```

An observer attached as the sandbox enters the tree must see the finished tray when the scene reports ready. The `parts_tray` test then replaces the visible controls with its own tray. A right-click must reach that tray’s inspection handler. The search field must own the pointer at its centre and near all four corners, and Ctrl+F must focus it.

The replay starts the configured game scene, uses a temporary save slot and checks the draft during placement, cancellation, undo, restore and the trip to the range. It also rolls out with two uncommitted previews and compares the actual flight blueprint with the original seven installed parts. The opening image check inspects all 24 visible model interiors.

The replay checks keyboard focus in both directions, accessible labels and pointer targets, including the bottom edge of the Assemblies sheet. It installs the first and last suggestions in each bay and checks both the installed part and the focus destination. It also checks that the floor stays full width while the Engineering inspector changes size, switching back to an empty bay restores its starter parts and an embedded workshop never allocates the floor’s placement controls. Screen readers and touch devices still need hands-on testing.

See also the [parts tray](../parts-tray/README.md), [stage strip](../stage-strip/README.md) and [daylight hall](../hall-daylight/README.md) playtests.

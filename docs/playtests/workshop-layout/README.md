# More room for the vehicle

The Workshop opens with the catalog on the left, live estimates below the vehicle and launch controls at the top. A line marks the active bay and camera options. Selecting a part adds a stripe to its row and reveals **Specs** and **Pin**.

![Rocket workshop with the host picker below the vehicle](workshop.png)

The screenshot shows Spire in a combined 1280 × 800 preview of #84, #86, #95, #97, #98 and #103. It uses the original Open Orbit hangar and craft. The subsequent preview and empty-bay refinements leave this opening view unchanged.

## From a preview back to the catalog

1. Start with Spire in a separate test profile. Search for **sprit** and press **Enter** on the matching part. Look for the Escape hint and the selected row. The inspector occupies its own column. The camera fits the remaining space and **Flight estimates** stays available.
2. Open **Specs**, then press **Escape**. Focus returns to Specs and the placement preview stays open. Dismiss **Engine sets** and **Flight estimates** the same way. Each should return to its own button.
3. Select **Side**, then **Mirror**. Press **Escape** to dismiss the pair. Both previews and the row highlight disappear, leaving the search in place. Focus returns to the row or to Search if the row has moved off the page.
4. Drag Sprit to the starboard connector. The part count should go from seven to eight. **Undo** restores Spire. Repeat with **Surface** and a point on the hull, then press **Escape**. The next selection must start without the previous surface point.

## Switch from a catalog part to a branch

1. Select the installed Cask on Spire. Preview Drum, open **Adjust** and choose **Copy branch**. Drum should lose its highlight. **Specs** and **Pin** disappear, leaving the cancellation hint visible.
2. Press **Escape**. The preview disappears and focus returns to the installed part selector. Try **Move branch** the same way. The design and the search text should stay intact.
3. Search for **xxx**, focus **Browse all parts** and press **Enter**. The first result should receive focus. Press **Enter** again to preview it.

## Start from a blank stand

Choose **New rocket**. A single prompt above Search asks for the first part. The estimate values stay hidden and **Roll out** is disabled. Choose a pod and cancel once with **Escape**, then select it again and install it. Estimates should appear. **Undo** returns to the empty stand. Try **Redo**, then **Adjust → Remove**. Search should receive focus when the inspector disappears.

## Keep a design between sessions

1. Choose **Save design**, change the vehicle name and choose **Save design** again. The same design number should appear both times. Open **Library** to check the updated name.
2. Open **Spire**, select Cask and open **Library → Assemblies**. Choose **Save branch** and return to **Assembly**. Look for **Assembly collection updated** below the estimates. Reopen **Assemblies**, select that new entry and choose **Remove… → Remove assembly**. The same message should appear when you return.
3. Use the save button on the top bar or press **Ctrl+S** (**Cmd+S** on macOS). The top bar confirms **Workshop saved**. When the confirmation fades, the muted line below the estimates still describes what the button does. If the write fails, keep the workshop open and retry after checking disk access and free space.

## Reproduce

Run from the root of the project. The rendered command needs a display.

```sh
python3 tools/check.py --suite workshop_layout --phase-timeout 0
python3 tools/check.py --suite workshop_layout --rendered --phase-timeout 0
python3 tools/check.py --suite mount_input --phase-timeout 0
python3 tools/check.py --suite site_ui --phase-timeout 0
```

The layout check uses the real controls, including keyboard selection, projection of a socket onto the screen and pointer input after dismissing a preview. The site check covers the compact site toolbar. The mount check exercises the two drag targets.

The original 595 × 475 view now measures 643 × 518 logical pixels with a full inspector. The compact inspector in [#97](https://github.com/NightTrek/open-space-program/issues/97) docks below the hangar, giving it 968 × 518. This moves the centre of the view when a preview opens. The inspector and the scene never overlap. The original Open Orbit craft, room, lighting, camera controls and attachment calculations are reused.

# Inspect an assembly before placing it

Run `godot --path .` in a disposable profile with Godot 4.7.2. Start with **Spire** on its stand and **Cask** selected. The images show the actual 1280 × 800 sandbox with the Workshop, navigation and focus changes from [#107](https://github.com/NightTrek/open-space-program/pull/107), [#108](https://github.com/NightTrek/open-space-program/pull/108) and [#113](https://github.com/NightTrek/open-space-program/pull/113). The top-bar action reads **Save** on the branch by itself.

## Make a reusable copy

Choose **Library → Assemblies**. The left column shows what you are copying. The middle shows the two parts in the hangar. The right column lets you name the assembly and examine each part. Look for an underline under **Parts** and a rail beside **Cask**.

![Cask on the stand, the field selected and Save branch available](branch.png)

1. Type `Tidal stage` over the suggested name and choose **Save branch**.
2. Check the ID in the collection and in the header. In a fresh profile both should show **#1**. The branch now has **Place in bay** and **Remove…**. Neither command has run.
3. Save the workshop from the top bar. The header should confirm the disk write. The sheet still identifies the collection entry. The disk result belongs to the top bar even when a write fails.

## Follow one port

Choose **Open ports**, go to the second page and choose **Starboard** on **Towline #7**. Click **Open ports** again. Focus it with Tab and press Enter. Both times, check the page, the marked row, the name in the 3D view and the coordinates. They should all still point to Starboard. **Bottom** is another socket on that same engine.

![The selected Starboard port on the second page, marked on Towline in exploded view](ports.png)

Choose **Explode**. The callout moves with the engine. Inspection leaves the placement choice alone. In this example **Mate Top · Cask** is still the attachment proposed for the copy. Toggle **Explode** off and choose **Parts**. The row should now identify **Towline**. Check **Fit** and **Focus**.

## Use the keyboard

1. Tab to the 3D view. Its amber border and the instructions below it should appear together. The green marks still show your selected items.
2. Pan with the arrow keys and press Home to fit. Tab moves to **Fit** and restores the pointer hints. Shift+Tab returns to the preview.
3. Choose **Remove…**. Read the name and ID. **Keep assembly** takes focus first. Tab to **Remove assembly**, then press Escape. Focus returns to **Remove…**, the entry remains and the vehicle is unchanged.

![A focused 3D preview with an amber border, pan instructions and Towline selected](focus.png)

## Automated checks

```sh
python3 tools/check.py --suite assembly_menu --phase-timeout 0
python3 tools/check.py --suite assembly_shelf --phase-timeout 0
python3 tools/check.py --suite assembly_menu --rendered --phase-timeout 0
```

[The sandbox test](../../../tests/drafting/assembly_menu.gd) uses a new private slot. It blocks one staging write with a directory at the temporary filename, checks the previous file byte for byte and removes its fixture. It also recycles rows across pages with a long Unicode name and a large ID, checks both removal descriptions, and exercises the collection’s existing ID limit. The earlier shelf suite covers actual placement, 3D picking, filtering and stale selections.

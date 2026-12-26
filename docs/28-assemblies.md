# 28 · Save a stage and use it again

Build a lower stage once, inspect its open connections and install it on a second design. The same collection is available in both bays. A saved assembly includes a selected part and everything attached below it in the connection tree. It can be a stage, a radial engine pod, a wing with its landing gear or the entire vehicle.

## Save Spire's lower stage

1. Open a fresh sandbox or choose **Library → Spire**. Select **Cask**, part 6. The **Assembly** picker on the right shows the selection.
2. Open **Library → Assemblies**. **Current branch** should show two parts, Cask and Towline. If you see only the motor, return to **Assembly** and select its parent instead.
3. Enter **Beryl lower stage**. Choose **Save branch**. The new entry contains the tank's actual fill, the fitted engine, its enabled state and its firing number.
4. Choose **Open ports** and select **Top** on Cask. Rotate the model, use **Focus** or turn on **Explode** to check the joint. The coordinates refer to the saved root. The exploded view separates pieces for inspection only.
5. Press **Save** on the top bar to keep your whole workshop on disk. **Save branch** adds to the shared collection. **Save design** in the bay files the vehicle you are building.

![The detached lower stage in the assembly collection, with the Cask top connector identified.](assets/assembly_archive.png)

The two parts weigh 23 tonnes loaded, including 20 tonnes of propellant. Their original parent, the separator above Cask, remains on Spire. Changing that ship later leaves the saved stage alone.

## Install on another booster

Start **New rocket** and name it **Aster**. Follow the [first five steps of the rocket recipe](13-engineering.md#build-from-a-blank-bench). Place Wayfinder, Veil 400, Drum, Kite and Fallow 160 in order. Put Kite and Fallow 160 in stage 1. Leave the separator selected.

1. Choose **Library → Assemblies** and search for **beryl**. Select the saved entry and choose **Place in bay**.
2. Choose **Below**. Check **Bottom → Top** in the inspector. Use the **Stages** menu to confirm that the lower motor still fires at stage 0.
3. Select **Fit**. The highlighted hardware is a preview. The installed mass still reads 7.28 tonnes. If the branch faces the wrong way, choose another connector or rotate it before attaching.
4. Choose **Attach 2 parts**. The rocket now weighs 30.278 tonnes. Try **Undo** and **Redo**. A complete placement, including mirrored or radial copies, counts as one edit.

![Aster's five installed parts and the proposed two-part stage at the lower end of the separator.](assets/assembly_fitting.png)

For mounting away from a named socket, choose **Surface** and click the receiving hull. Selecting another host requires a fresh surface point. For a large pattern the inspector reports how many copies it is showing. **Build full pattern** installs the requested count. **Cancel** leaves the vehicle as it was.

## Try a different bay

Save the design, switch to **Aircraft bay** and start a blank vehicle. Choose the same entry and **Place in bay**. You can start a design with the entire assembly. You can also save a wing, an engine pod or a gear unit from Swift and use its connectors on a different craft.

Removing an entry from the collection asks you to review its name and number. Press Esc to keep it. **Remove assembly** deletes the library entry. Copies already placed in either bay and ships in flight remain independent. Make another save to retain the change.

## Verify the flight

Return to **Vertical bay** and roll out Aster. Start **Guide to orbit**, pause and advance to 142 seconds. Inspect the released stage in **Flights**. Save the game, restore it, select the primary and advance 278 seconds. In the example the upper stage has completed insertion with about 2,921 kg of propellant.

![Aster in orbit after a restart during ascent. The highlighted orbit is nearly circular at 150 km altitude.](assets/assembly_flight.png)

The [five-session sandbox test](../tests/drafting/assembly_day.gd) follows this sequence. Its final low and high points are 149,971.985 m and 150,007.848 m. Both checkpoint generations remain playable.

```sh
python3 tools/check.py --suite subassemblies --phase-timeout 0
python3 tools/check.py --suite assembly_guards --phase-timeout 0
python3 tools/check.py --suite assembly_day --phase-timeout 0
python3 tools/check.py --suite assembly_day --rendered --phase-timeout 0
```

The proposed [blueprint rules](proposals/subassemblies.md), [collection controls](proposals/assembly-shelf.md) and [placement and scaling notes](proposals/assembly-fit.md) explain the stored data, verification cases and choices awaiting review.

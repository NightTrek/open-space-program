# Read a launch estimate

Start a fresh workshop with `godot --path .`. Keep **Spire** in the Vertical bay at Vela. Open **Flight estimates** below the vehicle.

![Spire’s three mass readings and two stage events. The Close button has the keyboard focus ring.](spire.png)

**Launch mass** is 30,278 kg. Of that, 25,700 kg is propellant. The 4,578 kg dry mass accounts for the rest. The two rows describe the first cutoff in each firing event. **Deck Δv** uses the pressure shown at the top. **Vacuum Δv** opens a separate estimate. Expect the flight itself to account for air, gravity and spool-up.

## What to try

1. Press Tab from **Close**, then Enter on **Balance & geometry**. Read the centre of mass along X, Y and Z in metres, thrust moment and lifting area. The control stays under the pointer while the values appear below it.
2. Open **Propellants** and return with **Flight estimates**. Check that the values are still expanded and the focus is back on **Propellants**. Repeat with **Vacuum Δv**. Escape returns to the workshop.
3. Choose **New rocket** and reopen the estimate. The empty stand has no stage columns. The first-part prompt stays visible, and **Load paths** explains that it needs a part. Click its disabled area and verify the estimate stays open. Install a Wayfinder pod and check that **Load paths** now opens, even before adding an engine.
4. Visit the Aircraft bay with **Swift**. Check the lifting area under **Balance & geometry**. Compare Vela and the airless site Skein. The selected site's conditions and deck thrust should change. The installed lifting area should stay the same.

## Reproduce the checks

Use a display for the rendered run.

```sh
python3 tools/check.py --suite estimate_menu --phase-timeout 0
python3 tools/check.py --suite estimate_menu --rendered --phase-timeout 0
python3 tools/check.py --suite site_ui --phase-timeout 0
python3 tools/check.py --suite library_menu --phase-timeout 0
```

The fixture also builds seven events with multiple warnings. It checks every stage, the selected warning after visiting another view, the complete centre-of-mass text for large values and the unchanged vehicle snapshot. The test reads Godot’s accessibility properties. A screen reader still needs a separate playtest.

The image comes from the production scene on Linux, Godot 4.7.2, software rendering at 1280 × 800. The local review combines the estimates panel with the proposed [Library](https://github.com/NightTrek/open-space-program/pull/86), [palette](https://github.com/NightTrek/open-space-program/pull/95), [placement](https://github.com/NightTrek/open-space-program/pull/106), [workshop](https://github.com/NightTrek/open-space-program/pull/107) and [navigation](https://github.com/NightTrek/open-space-program/pull/108) changes. It shows a scripted walkthrough with a disposable profile.

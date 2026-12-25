# Sandbox startup

Pending human review. The changes here are presentation and application wiring. They do not add progression rules, fees, content gates or simulation limits.

## First flight

The configured main scene opens the vertical workshop with Spire, a complete example. Use **New rocket** to start with an empty bench. Choose **Aircraft bay** to inspect Swift or **New plane** for a blank airframe. The library still includes Dart, Spire and Swift. Every design uses the existing parts catalog, attachment solver, stage controls and physical flight model.

For a first orbital flight, roll out Spire, keep the 150 km target and press **Guide to orbit**. The computer handles ignition and separation. Manual flight commands take over from guidance. Use **Flights** to select another vehicle or watch the released booster, and **Map** to inspect the orbit. Assembly work pauses time on the range.

## Designs and checkpoints

The sandbox uses one workshop with one shared library and range. Changing bays files the working design if needed and resumes the most recent design in the other bay. Opening a blank bench keeps the outgoing vehicle in the library. **Rotate copy** creates an independent design with the other orientation. Undo and redo apply to the active editing session.

**Save design** files the current blueprint in memory. **Save** writes both bays, the library and every flight to the existing workshop checkpoint. **Restore** loads that checkpoint with flight playback paused. Each successful replacement of a valid checkpoint automatically preserves the previous version. **Load backup** restores that previous version into memory without overwriting the current file. A malformed primary cannot replace a valid backup. Files use the existing workshop format and project identity. No campaign or training checkpoint is read or changed.

Use Ctrl or Command with S to save, O to restore, Shift+O to load the backup and N to start a blank design in the current bay. A shortcut takes priority over flight controls so a save cannot pitch a guided vehicle.

## Verification

Run `python3 tools/check.py --suite sandbox_day --phase-timeout 0` for the player journey or `godot --headless -- --self-test` for the production smoke test. The latter uses a disposable checkpoint. The campaign and training regression scripts load their original scene explicitly. The new sandbox journey follows the project's configured startup scene, builds a two-stage vehicle from an empty bench and exercises both bays, launch, stage selection, guidance, save recovery and a second flight in the same world.

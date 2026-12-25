# Program and fleet integration

**Pending human review.** This is an implementation record for testing the flight foundation. It adds no mandatory contributor workflow, progression, price, crew penalty, vehicle count or time quota. Any future restriction needs a recorded human decision in [the review record](../constraint-review.md).

## Current choices and observations

The sea-launch sandbox in [the controller](../../client/program/main.gd) starts a new program in memory with the two-stage Kestrel selected. The shipyard can make arbitrary length stacks. It sends a deep copy to a new vehicle. A vessel remains in the fleet after switching views or landing. The current starting deck and direction are shared for these example flights. Vehicle contacts with other vehicles are not simulated by the launch demonstration.

[The fleet](../../core/program/fleet.gd) advances on a common clock in seconds. Opening the program desk, shipyard, log or training pauses fleet progression. Flight and map use the current rate. The default 1× and the 10× and 100× buttons are conveniences. The 500 s and 4,000 s jumps were chosen to cover the example ascent and descent, and can be repeated or replaced by other time steps. A jump leaves the game paused. A completed flight stops consuming flight time at contact. Neither the world nor its other vehicles stop as a result. The log shows mission events at their measured times inside the jump. Paging is a presentation choice with no effect on the number of ships, stages or events.

The map shows an instantaneous two-body conic using the [flight model](dynamics.md). Atmospheric drag, thrust and contact alter that trajectory. The distance view scales to the active ship. Its zoom buttons and the five degree and ten percentage point cockpit adjustments are input steps for this layout. They do not quantize the numerical solver. Velocity changes in this demo act in the equatorial plane. Flight history reports initial mass, spent propellant, dropped mass and current mass. Contact speed is diagnostic.

[The archive](../../client/program/archive.gd) writes a temporary file, compares what it read back and validates a separate fleet before committing the new save. Replacing a valid program also copies the old file to a temporary backup and renames it. A damaged primary does not overwrite that previous valid copy. Restore replaces the entire in-memory program only after version, geometry, mass, state, time and references validate. Unknown revisions have no migration and cannot currently be loaded. Earlier training checkpoints stay separate at their existing paths. The working title in project settings preserves the original user data directory. No autosave or network storage runs.

## Evidence and alternatives

Run `python3 tools/verify.py` and the rendered variant on a display. The trainer, both vehicle designs, launch, recovery, drawing, game controls, saved programs, failed restores and inactive copies all run in isolated temporary directories. Check counts identify missing test output. They are derived from the cases already present. They set no requirement for how many tests a future feature needs. The rendered log test records a regression in which a panel obscured the times and activity labels. The optional `godot --path . -- --self-test` path also works in a packaged executable, uses its own temporary slot and does not read player saves.

A later human review could choose continuous flight during editing, a default pause when opening the map, individual time entry fields or a named multi-slot archive. Leave the program free of penalties and automatic save replacement while reviewing these choices. They can be changed by adjusting navigation, the speed controls or the save UI without changing the engine clock. To reverse the launch integration entirely, restore the previous main scene and retain existing user data. The training scenario still opens independently.

**Human reviewer and decision** are pending.

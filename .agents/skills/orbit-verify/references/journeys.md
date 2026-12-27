# Journey field guide

Use the [suite declarations](../../../../tests/suites) for current phase IDs, minima, rendered evidence IDs and scripts. Inspect those scripts and the run reports for individual assertion IDs. These examples help a tester find cross-screen behavior. They are a starting set. The declared registry remains the inventory.

| User intent | Entry and action | Focused reproduction | Evidence beyond the first screen |
| --- | --- | --- | --- |
| Build and keep a craft | Start in the vertical workshop, search for a part, attach it, switch bays and save | `python3 tools/dev.py focus sandbox_day --rendered` | Restore in a new process. Check part identity, connector and ignition stage. Confirm the other bay still has its own design. |
| Fly two vehicles | Launch, guide the ascent, switch focus, save and restore | `python3 tools/dev.py focus sandbox_day` | Verify focused vehicle, paused state, resumed guidance, backup and recoverability. |
| Resume from the flight centre | Open the centre with F1, choose a live flight, then test a stale selection | `python3 tools/dev.py focus centre_day --rendered` | Inspect which vehicle resumed and whether a late action mutated another flight. The injected stale action is a defensive test, separate from ordinary input. |
| Return to an open dialog | Start a library edit, visit the centre and return | `python3 tools/dev.py focus centre_return --rendered` | Check the pending fields, focus and cancellation. See [the original issue](https://github.com/NightTrek/open-space-program/issues/53). |
| Display a long title | Enter a design name containing an unusual line separator | `python3 tools/dev.py focus centre_titles --rendered` | Inspect row bounds and underlying saved text. Confirm every reported case survived output parsing. |
| Inspect docking ports | Open the port picker and change camera | `python3 tools/dev.py focus berthing_ui --rendered` | Inspect both panels, selected collar and local brightness distribution. A shared palette reaches this view. |
| Compare clock partitions | Replay powered flight over equal elapsed time with different step groups | `python3 tools/dev.py focus clock_partitions` | Compare tank mass, impulse, cutoff and the first diverging tick. This is a simulation test with no visual claim. |

For a new feature, describe the starting state, route, actual input, expected transition, alternate entry or failure, durable effect and relevant suite. Add the executable test in its owning domain. Keep image names and counts in the registered declaration.

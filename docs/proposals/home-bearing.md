# Oriel and the rotating surface

[Task #51](https://github.com/NightTrek/open-space-program/issues/51) · [Pilot guide](../survey-pilot.md) · Pending human review of any added constraints

## What the sandbox measures

The read-only [HomeBearing](../../core/flightline/home_bearing.gd) observation is for one selected piece. It uses the centre of that body at its integrated epoch, excluding the pending fraction of a tick. The distance is a great-circle arc on the smooth reference sphere. The inward or outward speed is signed climb. The tangential speed subtracts rotation at the vehicle position. Bearing and ground track are radians clockwise from local north. Positive along and cross components point forward and right. Undefined angles are null. The UI leaves a gap instead of displaying a false north. The dial rounds degrees modulo 360.

The selecting view asks for a real launch point only when the original ground-start event and the complete current primary key agree. Practice pairs start in orbit. A mark records latitude, longitude and the full primary key. A point on a different body cannot name a location here. Marks are temporary display state. There is no new save field, fuel charge, radio range, pilot eligibility, command lock or change to career progression. Steering, ascent, approach, docking and aircraft circuits retain their existing authorities.

## Lifetime and costs

`read(line, mark)` returns a new result. Its scope has local object identities as well as a stable launch ID, piece and frame. Pass the previous result to `continues` before carrying a sighting forward. The visible deck also discards its watch on exit. A successful restore can reconstruct the same vehicle IDs with a different live object. A failed restore leaves the prior selection intact.

The history cursor stores the solved time, piece and count of existing same-time ties. Unchanged event counts need no scan. On an append, a binary search and a suffix scan check the selected piece for crossings. This detects a visit to another primary and back during one display interval, including a crossing inserted before an already recorded pending command. It assumes the live history stays ordered and equal-time entries preserve order within a piece. The reader cannot infer a brief focus change between two samples or detect arbitrary in-place rewrites of an event log. The host invalidates on observed changes. Process-local identity values never enter a save or a replay file.

The [portrait](../../client/flightline/oriel/portrait.gd) is original procedural geometry for this game. The casting, optics, yoke and bench use a cached, isolated 3D view. A second view places the moving brass carriage in front with the same camera. Its shadow does not move over the cached casting. The dial and text still work headless. Opening the sight pays for setup. On one shared Linux software renderer an early comparison measured a median of roughly 213 ms per full repaint and 12 ms for a bearing-only update, including the window. A separate cold shader-cache run took about 1.66 s for the first display. These are exploratory measurements on a CPU renderer. They establish no frame budget or device requirements.

## Reproduce

Run each suite with `python3 tools/check.py --suite NAME --phase-timeout 0` and again with `--rendered` on a display.

| Suite | What would expose a fault |
| --- | --- |
| `oriel_bearing` | Signed rotation, a fractional clock, a stale primary, equal and opposite fixes, and a crossing hidden between display samples |
| `oriel_controls` | Keyboard staging behind a panel, held trim, anonymous numbers in the accessibility tree, an accidental save mutation or a surviving stale watch |
| `oriel_portrait` | A misplaced index, a missing park position, a stale foreground after hiding, or changes to the cached base on a bearing update |
| `oriel_day` | A three-process Swift circuit, an independent spherical-coordinate and haversine calculation, a live turn, a reload, a practice pair with no ground launch and a return to the saved Swift |

The control checks first exposed twelve labels that gave a number or a dash without naming the measurement. They now verify the accessible name and explicit unavailable state. This checks Godot's labels. It does not certify a particular screen reader. The production self-test opens the instrument after a real powered ascent and checks that taking a mark did not change flight state.

## Alternatives and reversal

A persistent waypoint library could support several targets, including sharing them between flights. It would need a separate save and ownership design. The present option is a temporary sighting that leaves the controller and existing save schema untouched. Removing the optional mount in the sandbox and the associated checkride steps restores the earlier deck. The simulation requires no conversion. Any proposal to limit destinations, crew, range or eligible flights needs a human decision in the [review record](../constraint-review.md).

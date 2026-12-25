# Final approach and physical docking

**Pending human review.** This is an optional planar flight aid and an adjustable example coupler. No new minimum or maximum approach distance, docking permission, fuel reserve, cargo consequence or time limit is proposed. The [human review record](../constraint-review.md) governs any later rule change.

## What the pilot sees

A [rendezvous](navigation.md) ends at a chosen offset with matched inertial velocity. At a 1,000 m offset from a circular 200 km orbit, the target's local horizon turns fast enough to create approximately 2.03 m/s of lateral drift. The [pair controller](../../core/proximity/controller.gd) follows these same two vehicles from that moment. It does not reset their orbits. It selects the approaching face of a two-sided port. The displayed gap is measured between the port faces. The example uses 6 m between centres at nominal mating, giving a gap of 994 m at the start of this approach.

Signed axial displacement increases away from the selected face. Lateral displacement increases along the target's radial outward direction. Closing speed is the negative derivative of port range. Relative speed includes lateral motion and rotation of the target frame. The straight-line stopping estimate uses positive closure squared divided by twice the available acceleration. A negative estimate denotes unavailable thrust. This estimate omits orbital drift and response latency.

- `guide` aligns the axes, targets the approach and corrects radial drift. A missed pass triggers outward travel to clear the engagement zone before another attempt. The inherited 1 m/s advisory inside 50 m informs the example guidance profile. A pilot can fly a faster pass.
- `in`, `out`, `up` and `down` hold a translation command. `rcs` takes signed inward and outward-radial accelerations in m/s². `brake` opposes measured motion and holds the resulting offset with physical thrust. `coast` removes thrust. `axis` and `rate` supply pointing error in degrees and drift in degrees per second.
- `abort` releases soft capture, disables the latch and commands outward thrust until the pilot changes mode. `cancel` shuts down translation and returns the two unlocked vessels to independent flight. `undock` opens the locked joint and releases its spring. The controller keeps reporting drift until cancellation. A released coupler must clear its physical stroke before re-engagement.

## Shared flight and saves

Use `Pair.station(altitude_m, angle_rad, mass_kg)` for a passive circular-orbit vehicle. The example station starts at 200,000 m altitude and 0.75 rad inertial angle with 100,000 kg of dry mass. Store and advance this vehicle like any other fleet member, including before rendezvous. It can acquire new orbital motion through contact and separation. A second coasting player ship also works as a receiver.

Call `pair.begin(chaser, target, guided, fixture)` to take over two distinct orbital vehicles. The receiver coasts while the chaser supplies translation. Use `pair.command(chaser, target, id, value, lateral)` and `pair.advance(chaser, target, seconds, observer)`. An active pair replaces both independent advances. The observer receives event names such as `Soft capture`, `Locked`, `Missed` and `Propellant exhausted` with the chaser's elapsed seconds at the event. The caller records immediate commands. The controller defines no payment events.

Store both vehicle states, fleet identifiers and `pair.snapshot()` together. Restore both vehicles before calling `pair.restore(snapshot, chaser, target)`. The `proximity/1` format keeps the selected face, fixture, controls, dwell, spent fuel, dissipated energy, release status and measured poses. A saved lock must match both projected world poses, including velocity. Comparing in the original angular coordinates preserves precision on orbits containing many complete turns. A failed restore leaves the previous pair intact.

## Provisional physical assumptions

[Frame](../../core/proximity/frame.gd) resolves motion in the target's rotating local basis. [Thrusters](../../core/proximity/thrusters.gd) use the measured gravity difference, Coriolis, centrifugal and angular acceleration terms to request a trajectory correction. The actual free trajectory is integrated by the [flight model](dynamics.md) at 120 Hz. Both positions use the chaser's sample grid while the clock of each vessel keeps its own fractional tick. Coasting can skip intervals where even the sum of both surface gravities cannot close the remaining distance to the port sphere.

The example translation jets draw from the active propulsion stage and use its exhaust speed, installed force and remaining fuel. The demonstration acceleration defaults to 0.1 m/s² from [the original approach](../../core/approach.gd). Hardware force can be lower. The jets point independently of the idealized attitude controller. There is no separate rotational fuel or torque model. The guidance profile targets 0.8 m/s in the final corridor, reserves acceleration for lateral correction and uses a one-second velocity response. These values tune automatic steering only.

The [fixture](../../core/proximity/port.gd) takes its defaults from [NAV-04](../04-navigation.md) and [the training capture model](../../core/capture.gd). It can override each measurement.

| Field | Demonstration value | Physical interpretation |
| --- | --- | --- |
| `reach_m` | 6 m | Combined central spacing at nominal contact |
| `range_m` | 0.25 m | Engagement radius |
| `offset_m` | 0.08 m | Lateral tolerance |
| `speed_mps` | 0.20 m/s | Inward or stationary engagement speed |
| `axis_deg` | 3° | Axis error |
| `rate_deg_s` | 1°/s | Relative angular rate |
| `dwell_s` | 2 s | Damping interval |
| `rcs_mps2` | 0.1 m/s² | Example translation acceleration |
| `release_mps` | 0.20 m/s | Spring separation speed |
| `clearance` | true | Coupler available |

Soft capture progressively removes relative velocity and integrates the remaining travel. It records the loss in relative kinetic energy using reduced mass. If motion leaves the envelope before lock, the joint releases. A rigid lock maintains the resulting measured local pose. The two vehicles coast about their combined centre of mass under Vela gravity. The spring applies equal and opposite impulses. Neither body is pinned to a prescribed orbit. These examples omit extended hull collisions, flex, damage, three-dimensional attitude, gravity gradients across the locked assembly and atmospheric docking.

## Evidence and alternatives

Run `godot --headless -s tests/proximity.gd`. The [scenarios](../../tests/proximity.gd) launch from Vela and fly finite transfers to both the station and a real second vehicle. They compare one jump with split steps and a saved approach. They exercise manual translation, overshoot, retreat, last-tick abort, a changed contact envelope, complete propellant depletion, a decade of coupled coast, momentum on release and independent drift.

For the station example, the reference flight reached soft capture 301.683 s after a 1 km handoff and locked two seconds later using approximately 17.863 kg of propellant for final approach. These observations describe that vehicle and epoch only.

A human reviewer can retain the adjustable example, replace it with per-part measurements or offer a free-flight exercise without capture. A future automatic safety interlock could prevent intended close passes. Keep that intervention inactive pending a human decision. To reverse the example, leave manual coasting and thrust available, remove automatic recommendations and preserve fixture values already serialized in flights. Compare a deliberate overshoot and a last-tick abort before deciding.

**Human reviewer and decision remain pending.**

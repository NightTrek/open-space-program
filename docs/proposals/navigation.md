# Maneuver planning around Vela

**Pending human review.** This is an optional navigation aid. A player can keep flying manually, replace a queue or cancel before or during a burn. No gameplay limit on altitude, elapsed time, number of nodes or encounter distance is proposed. All automatic suggestions can be discarded. The [review record](../constraint-review.md) describes how to approve, narrow or reverse future constraints.

## Flight contract

[Planner](../../core/navigation/planner.gd) runs the same [Vehicle](../../core/flight/vehicle.gd) as a live ship. A command specifies an ignition delay in seconds from the queue's original epoch, a signed tangential velocity change in m/s toward increasing inertial angle, and a signed radial velocity change in m/s outward. A negative tangential component brakes an eastbound ship. A zero vector creates a waypoint. Each burn holds pitch relative to the moving local horizon. Its requested delta-v measures integrated thrust acceleration. Gravity, rotation of that local basis and drag affect the actual inertial velocity change.

```gdscript
var queue := Planner.new()
var commands := [
	{"offset_s": 5.25, "tangential_mps": 30.0, "radial_mps": 40.0},
	{"offset_s": 60.0, "tangential_mps": -55.0, "radial_mps": 0.0},
]
var forecast := Planner.preview(ship, commands, target)
if forecast.ok and queue.set_plan(ship, commands):
	queue.advance(ship, 5.4)
	var saved := queue.snapshot()
```

[Plan](../../core/navigation/plan.gd) compiles commands before replacing a live queue. A successful assignment with burns takes control of pitch and thrust and coasts to ignition. Multiple commands cannot drive one engine at once. The ignition is the first 120 Hz flight tick at or after the selected epoch. Each stage spends mass according to the constant-exhaust-speed rocket equation. The planner divides the required propellant by the engine's full mass flow, rounds the duration up to a whole tick and reduces throttle evenly to deliver the requested impulse. After depletion it separates empty hardware and recomputes the next stage's burn with the lighter stack. The receipt gives the actual start, duration, cutoff, pitch, fuel and final stage for each node. A vector beyond the available propulsion, an invalid numerical input or overlapping intervals leaves the previous queue intact and explains the failed calculation in `reason`.

Call `advance(ship, seconds, observer)` in place of that ship's regular advance. The optional observer receives an event name and the ship's elapsed seconds for ignition, cutoff, staging, waypoints and flight events. Propagate all other ships through the same interval on the fleet clock. The queue controls only the given ship. Call `cancel(ship)` before taking manual control. It shuts off an active burn and preserves the fuel already spent. A surface contact interrupts the automation. The pilot can resume using the existing vehicle controls.

Serialize the ship state and `snapshot()` together with full numerical precision. The `maneuvers/1` snapshot contains the starting flight state and command list. An empty dictionary means no pending burns. Restore the ship first, then call `restore(snapshot, ship)`. A replay on a clone reconstructs the cursor and active segment and compares the ship's clock, controls, stage, remaining mass and trajectory. A failed replay preserves the live queue. This detects inconsistent saves and never assigns a replacement position or velocity to the live ship.

## Prediction and targeting

- `preview(ship, commands, target, horizon_s)` clones each ship. It returns the future flight state with periapsis, apoapsis and orbital period, a sampled path in inertial angle and altitude, burn receipts, total fuel, delta-v and duration. The horizon defaults to the last cutoff. A longer horizon continues the coast. Target prediction uses the target's current flight controls. Replan if the target or its queue changes.
- [Geometry](../../core/navigation/geometry.gd) reports displacement and relative inertial velocity in the target's local basis. Positive closing speed means range is shrinking. `closest_approach(ship, target, seconds)` follows the current controls without a new queue. The forecast checks endpoints and refines sign changes of closing speed to flight tick resolution. It samples 128 intervals over the prediction or more for long orbits, with a spacing of at most one twenty-fourth of the shorter current period, and includes queued boundaries. Fast encounters in a highly eccentric or powered segment could escape sampling. This is an estimate, with no collision or automatic docking consequence.
- `phasing(ship, target)` gives the phase angle, required lead, ideal wait, transfer time and two impulsive velocity estimates for circular co-rotating orbits from current radii. Equal mean motions cannot close a phase gap by waiting. Check `wait_defined` before using `wait_s`. This estimate alone does not queue or execute burns.
- [Rendezvous](../../core/navigation/rendezvous.gd) proposes finite burns for near-circular coplanar co-rotating orbits. `solve_rendezvous(ship, target, stand_off_m)` starts with a two-burn transfer timed from orbital periods. Overlapping orbits instead use a change of period, a far-side trim and an arrival burn. For a lower phasing orbit the example chooses enough revolutions to keep the initial estimate above Vela's atmosphere. The algorithm flies independent vehicle copies and adjusts four thrust components using a finite-difference Jacobian and a damped Newton step. The arrival objective is a configurable offset along the target tangent and matching inertial velocity. The example uses 1,000 m, with the approach side chosen to reduce crossings before braking. Relative position subsequently evolves under gravity. No station keeping, contact or docking occurs automatically.
- Solver convergence uses a position residual of 0.1 m and relative speed of 0.0001 m/s. These are internal numerical goals. The solver reports a failed estimate for unsupported orbital geometry, a thrusting target, unavailable propellant or a correction that no longer improves. This leaves custom nodes and direct controls available. It does not claim optimal fuel use or guaranteed closest clearance. Substantial eccentricity, a poorly conditioned transfer or an intervening target maneuver can invalidate a proposed meeting. Very long forecasts cost additional path memory and CPU time.

## Evidence and review

The physical assumptions come from [NAV-01 and NAV-02](../04-navigation.md) and the [flight demonstration](dynamics.md). The optional solver uses the same Vela gravity, level nonrotating world, 80 km atmospheric extent, planar point masses and instantaneous steering. The default stand-off and numerical precision goals are demonstration choices. None is a proposed rule governing which ships may approach.

Run `godot --headless -s tests/navigation.gd`. The [scenarios](../../tests/navigation.gd) compare an analytic circular transfer and a known conjunction with numerical predictions. They launch two-stage and three-stage rockets, exercise a burn across separation, resume during thrust, reject invalid queues atomically, and compare the predicted and flown clocks, fuel and trajectory. Independent 150 km to 200 km, reverse and equal-altitude launches measure terminal miss, relative speed and closest passage. Their tolerances detect drift in these reference cases.

A human reviewer can decide whether to retain a suggested stand-off, ask the pilot for every estimate, or leave all offsets and burn times to manual entry. A future mandatory separation or automatic braking rule would prevent some intentional approaches. Keep either inactive pending explicit human review. Compare a custom zero-offset solution with the demonstration offset before deciding. To reverse the suggestion, remove the default and keep the configurable solver and recorded command list. Existing saves depend on the command semantics and vehicle state only.

**Human reviewer and decision remain pending.**

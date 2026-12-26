# Search for transfers to moving bodies

**Pending human review.** [MovingTransfer](../../core/astrodynamics/moving_transfer.gd) is a separate, opt-in navigation calculation. The orbital atlas offers it for trips from a parent to one of its moons. It uses a detached [survey](../../core/astrodynamics/survey.gd) and the existing [impulse replay](../../core/astrodynamics/window.gd). Find transfer window remains available independently. Live flight, body data and saves keep their current behavior.

## Reference caller

The caller supplies a consistent snapshot, every relevant child of the parent, and explicit release times and flight durations. The [executable example](../../tests/astrodynamics/moving_transfer.gd) constructs those inputs, ranks alternative trajectories and replays the selected impulses. A minimal adapter could look like this.

```gdscript
const Transfer = preload("res://core/astrodynamics/moving_transfer.gd")

func compare(snapshot: Dictionary, waits: PackedFloat64Array, spans: PackedFloat64Array,
		current_revision: Callable, cancel: Callable) -> Transfer.Result:
	var q := Transfer.Request.new()
	q.revision = snapshot.revision
	q.current_revision = current_revision
	q.cancel = cancel
	q.epoch_s = snapshot.epoch_s
	q.frame = snapshot.parent.id
	q.parent_mu = snapshot.parent.mu
	q.parent_radius_m = snapshot.parent.radius_m
	q.parent_sphere_m = snapshot.parent.sphere_m
	q.initial = snapshot.ship
	var target: Dictionary = snapshot.target
	q.target = Transfer.Body.new(target.bounds, target.local, target.split_local)
	q.target.mu = target.mu
	q.target.radius_m = target.radius_m
	q.others.assign(snapshot.other_tracks)
	q.periapsis_m = target.radius_m + snapshot.altitude_m
	q.departures_s = waits
	q.durations_s = spans
	q.branch = Transfer.Branch.BOTH
	q.iterations = snapshot.iterations
	q.tolerance_m = snapshot.position_tolerance_m
	q.tolerance_s = snapshot.time_tolerance_s
	q.max_uncertainty_m = snapshot.position_uncertainty_m
	return Transfer.solve(q)
```

All states use scalar double triples in the same inertial axes and SI units. The initial position and velocity are relative to the parent at `epoch_s`. Align that epoch with the represented physical state, including any fractional tick. The two grids use seconds. Waits start at the snapshot. Durations extend from departure to sphere ingress. The outer boundary defaults to infinity for a root frame. Supply the actual sphere for a non-root parent.

Each track uses the [moving encounter contract](moving-encounters.md). Supply the destination separately and include all other relevant same-parent tracks in `others`. A split provider takes precedence over the absolute-time callback. Cover waiting and travel through the requested time tolerance. A changed vessel state, ephemeris, frame definition or requested plan requires a different revision. Keep inputs immutable during a search. The optional callbacks return the current revision string and a cancellation flag.

A sibling transfer can start at an actual, prepared release. Leave `initial` empty, set `source` to an ID in `others` and provide `release(epoch_s, wait_s)`. Return the parent-relative `position_m`, `velocity_mps` and the measured or estimated prior `release_mps` cost. The search checks the outward boundary and rejects a trajectory that re-enters it. Producing the escape from the original parking orbit remains the caller's responsibility.

## Ranking and verification

The number of trial trajectories is bounded by the two grid lengths multiplied by the number of requested senses. Each trial has a caller-supplied Lambert iteration budget. The crossing search subdivides according to the actual geometry. Cancellation and revision checks run during both searches. The default `NEAREST` branch uses the pole closest to the source velocity. `OPPOSITE` reverses that reference. `BOTH` compares the two. The default objective minimizes total release, departure and circularization speed change. `EARLIEST_CAPTURE` prioritizes arrival time. A finer or wider time grid may improve either result.

[TransferAim](../../core/astrodynamics/transfer_aim.gd) solves for a point on the moving sphere at the requested time. Energy gives the periapsis speed. Angular momentum gives the perpendicular offset b = rₚ vₚ / v at relative speed v. The specified pole chooses the preferred approach side. When the seed's transverse motion over the flight covers less than one sphere radius, a fixed coordinate axis supplies a reproducible side. This conditioning heuristic can change the arrival plane. An oscillating residual may shorten a step using a scalar secant estimate.

The first physical crossing is independently located from the parent conic. Contact, outward escape, an intervening body and a premature visit to the destination all disqualify that trial. The local conic must reach periapsis. Check the typed `Result.status` and `result.matches(current_revision.call())` before using `selected`. A stale, cancelled or invalid calculation exposes no selected path. `NO_SOLUTION` applies only to the trials attempted. Inspect `rejected` for reasons. A failed trial cannot establish an unreachable destination.

The sorted candidates expose each cost, both velocity changes, ingress and periapsis states, iteration count and residuals. Use parent axes at departure and destination axes at capture. Candidate times are offsets from the snapshot. For long waits retain the local durations in `entry.time_s` and `low.time_s`. Subtracting large absolute times can lose precision.

Position uncertainty combines the provider's bound with a numerical allowance of 32 binary64 epsilons times its outer radial bound. An optional caller limit applies to every track. Candidate `uncertainty_m` describes the target position. The reported convergence errors measure the nominal trajectory. They exclude propagation of ephemeris uncertainty, thrust errors, rotation, drag, terrain and simultaneous gravity. This stage evaluates a single local approach after ingress and omits any satellites orbiting the destination. This is an impulsive estimate. Before live use, a shared provider must drive actual crossings, finite burns and replay, followed by player review.

## Measurements and decisions

The synthetic inclined companion has eccentricity 0.36 and inclination 0.73 rad. A three-by-three grid at 32 system epochs produced 189 viable paths in 288 trials. Every epoch had multiple choices. The selected costs ranged from 1.63 to 4.75 km/s. The largest selected periapsis error was 0.142 micrometres rounded up. The requested numerical tolerances were 0.1 mm and one microsecond. The tests use 64 iterations per trial. These figures describe a fixture.

The [pole regression](../../tests/astrodynamics/transfer_pole.gd) reduced a 314 km offset reversal to less than one nanometre under tiny velocity perturbations. Reconstructing both 300 s polar flights recovered the requested relative speed within 10⁻⁹ m/s. A separate inclined eccentric sibling release re-entered its source on the nearest branch and succeeded on the opposite branch. A shifted epoch test retained six viable paths after a 10¹² s wait.

Review the preferred pole, optional alternate branch, uncertainty policy, ranking and sampling strategy before adoption. Alternatives include adaptive sampling around promising windows, multiple-revolution Lambert solutions and shooting a complete finite ejection. The current search sets no gameplay limits and does not guarantee a global optimum.

## Atlas adapter and player decisions

The [survey](../../core/astrodynamics/survey.gd) projects the existing circular ephemeris through a split epoch callback. The lower limit of a parent arc in the adapter includes the edge of its atmosphere, matching Forecast. The displayed parking orbit is sampled at the last integrated tick. The adapter passes the local state and numerical controls to a fresh request for each search. Synthetic tests exercise eccentric and inclined companion tracks, while the shipped catalog still uses circular motion.

The seven columns and five rows are a page of timings. The player can set both starting times, both steps and resample around any selection. With two senses this page attempts 70 trials. A first guess uses the existing departure solution or a half-ellipse duration. Initial column spacing is one eighth of the parking period divided by the column count, and row spacing is one third of the guessed travel time divided by the row count. Refinement halves the spacings and retains the selected times, respecting the earliest delay unless the player explicitly enters an earlier first column. Review these presentation choices, the 64 numerical iterations, 0.1 mm positional tolerance and 1 μs timing tolerance. They describe a particular search. An over-budget proposal stays available for inspection.

Closing, editing or changing flight cancels the worker. Its job holds the detached survey until the thread joins, including when the UI closes before the worker starts. The actual route goes through the same independent impulse replay as a single suggested window and the existing finite rehearsal. The atlas marks a physical result outside the rehearsal's current precision goals as **Off target**, preserving the choice to review it. Only explicit steps in the burn planner can install and arm commands.

An inclined Dart test at T+10,782,000.003125 s found 58 transferable paths and independently replayed every one. Lowest cost was 1,419.97 m/s. Earliest capture was 4,200.136 s after the current sample. The separate [Spire trip](../22-routes.md) uses no injected orbit.

# Escape from a parking orbit

**Pending human review.** [ParkingTransfer](../../core/astrodynamics/parking_transfer.gd) is an opt-in calculation. The game still uses its existing circular planner. This proposal covers a player vessel in a local parking orbit, two moving siblings, and a detached preview of three burns. The [reference caller](../../tests/astrodynamics/parking_preview.gd) reads the current game catalogue and stock hardware. The separate [tilted fixture](../../tests/astrodynamics/parking_transfer.gd) uses no catalogue data.

## Flight handoff

Construct a [moving transfer window](moving-transfers.md) with the source ID in `source`, its track in `others`, and the destination track in `target`. Include the remaining parent-frame bodies. Set both source and destination gravity parameters and radii. All tracks use the [bounded ephemeris interface](moving-encounters.md). Supply the frame and snapshot revision, time grids, numerical tolerances and inner Lambert budget as usual. Leave `initial` and `release` empty.

For a parking transfer, `departures_s` is the set of offsets from the represented flight tick to the first impulse. Each `durations_s` value spans the physical sphere exit to destination ingress. The calculation uses absolute system time for ephemerides and elapsed flight age for the three maneuver nodes. The adapter subtracts the unintegrated fractional tick from the system clock.

```gdscript
const Parking = preload("res://core/astrodynamics/parking_transfer.gd")
const Finite = preload("res://core/astrodynamics/finite.gd")

func prepare(window: Parking.Transfer.Request, craft: Finite.Craft, clock_s: float,
		options: Dictionary) -> Parking.Request:
	var q := Parking.from_flight(window, craft.state, clock_s, Finite.Drive.read(craft))
	q.children.assign(options.departure_children)
	q.arrival_children.assign(options.arrival_children)
	q.iterations = options.escape_iterations
	q.velocity_tolerance_mps = options.velocity_tolerance_mps
	q.correction_fraction = options.correction_fraction
	return q
```

Include the local satellites of each endpoint in the respective arrays. Keep track providers valid and immutable during the search. Use a fresh revision when the craft, flight clock, requested plan or ephemeris changes. Run `Parking.solve(q)` on an isolated snapshot. Its result exposes the selected physical path, alternatives, rejection counts and an inspectable `preview`. Costs include the parking impulse, the actual parent-frame correction and circularization.

An affordable path takes priority. The requested objective ranks affordable alternatives. If all exceed the stage budget, the least expensive preview includes the shortfall in m/s. Absent budget data yields `UNKNOWN_BUDGET`. In either case `result.rehearsal(current_revision)` returns an empty dictionary. It also rejects stale snapshots. An eligible result returns a detached three-node proposal. A caller using the same body identities and gravity adapter as live flight can pass it to `Finite.refine(craft, clock_s, proposal)` and inspect the physical residuals. The calculation never arms or executes a live queue. Custom worlds need the same ephemeris in the flight adapter, forecast and finite shooting before adoption.

## Physical construction

The initial parent Lambert trajectory supplies a desired outgoing velocity relative to the moving source. [Departure](../../core/astrodynamics/departure.gd) solves for a local post-burn velocity from the actual parking position. Let r be the parking radius, R the source sphere radius, W the requested speed there, θ the angle between the launch position and outgoing velocity, and s = |h|/(RW) for specific angular momentum h. The outward radial component of the unit sphere position along the velocity is √(1 − s²).

Conservation of the eccentricity vector gives

```text
a s² + b s − 1 + cos(θ) √(1 − s²) = 0
a = R² W² / (r μ)
b = ± sin(θ) (1 − R W² / μ)
```

Both signs are considered. For a slow elliptic exit the function can have two roots on one side. Its second derivative changes sign at most once on the positive interval. Splitting at the last stationary maximum isolates both roots. A radial escape has a direct energy solution. At a collinear endpoint the measured parking velocity supplies a reference plane.

Each candidate is propagated as an actual local conic. Surface contact, an earlier child encounter or a tangent apoapsis disqualifies an escape. The new state adds the source position and velocity at the measured crossing to the local vessel state. The ephemeris retains the rounding remainder of each epoch addition. A boundary targeting pass through `MovingTransfer` measures a velocity residual for the next departure estimate. The physical preview then coasts from the uncorrected exit to its separate correction time. The hypothetical boundary adjustment is never charged or commanded.

## Evidence and limits

Analytical launch tests span eccentricities 0.73, 0.99, 1, 1.3 and 4 at three distinct true anomalies. A separate 17,136-case sweep recovered the original launch velocities to within 4×10⁻¹² relative error. The inclined sibling fixture reconstructs each burn vector, independently searches for the destination and checks both apsides. Shifting all dates by 2⁴⁰ s preserved its cost, arrival time and blocker counts. Rotating all inertial vectors while scaling lengths by 32 and times by eight preserved the dimensionless trajectory, with four times the speed and the same propellant mass.

The stock Dart example used 16 sampled parking times, five escape iterations and 64 inner iterations. It used a correction at 50% of the central leg from Orra and 40% from Vela. The impulse previews cost about 2,013.15 and 2,003.39 m/s respectively. Independent chart replay recovered both target altitudes within a millimetre. The point-mass model assumes instantaneous burns, fixed spheres and nonrotating inertial axes. Thrust duration, pointing, propellant and tick coupling can change the best plan. Review the sampling strategy, budget ranking and correction timing before enabling an adapter. These fixture settings impose no gameplay limits.


A separate combined-flight check used the real gravity adapter, physical maneuver rehearsal and the active queue. With the 40% correction, the Vela departure reached 119.964 to 119.966 km around Orra for 2,090.72 m/s and 3,259.65 kg. With the 50% correction, the Orra departure reached 149.977 to 150.018 km around Vela for 2,045.44 m/s and 3,207.72 kg. The latter missed the physical speed tolerance of 0.02 m/s with a residual of 0.0422 m/s. Both queues delivered all three burns. The measured chart and actual ship agreed within six nanometres after a 4,500 s hold. This agreement checks reproduction of the measured firings and does not establish that every requested orbit is attainable.

## Optional continuity after release

A proposed `ParkingTransfer.Request.follow_release` setting separates the branch used for the initial ejection from the branch used to refine a released vehicle. With the existing default of `false`, the window's branch applies at every solve. A caller comparing opposite parent-frame directions can instead set this option to `true`. The two ejection guesses still include both senses when requested. Each later Lambert solve follows the nearer direction of that measured parent-frame state. Selecting the opposite branch a second time could reverse an already retrograde trajectory.

The test `python3 tools/check.py --phase-timeout 0 --suite parking_sense` demonstrates an opposite physical transfer from Vela to Orra with two subsequent nearest-direction Lambert solves. Its cost exceeds the stock stage budget. The chart can still show the geometry, and the rehearsal port refuses to make a fueled plan. The opt-in choice trades coverage of midcourse reversals for faster comparison of continuous directions. The original search and its ability to explore those reversals remain available. No flight limit or accepted direction has changed.

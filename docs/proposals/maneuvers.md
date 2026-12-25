# Three-axis maneuver programs

**Pending human review.** This optional engineering flight controller proposes a plan, rehearses it on detached vehicles and can fly it through the real actuators. The gains, numerical goals and transfer strategy below are candidate engineering choices. They impose no campaign, time, orbital altitude, maneuver count, customer, equipment or fleet size rule.

## Player controls

A maneuver gives an absolute time on the vehicle's elapsed clock, with three signed velocity components in metres per second. Advance an overdue draft to fly it at the next available tick. At the launch meridian a circular eastbound ship points toward negative Z, radially outward is positive Y, and the orbital pole is negative X. For any inclined orbit, use the following orthonormal basis.

- Outward is the normalized position relative to Vela.
- Normal is the normalized cross product of position and velocity.
- Forward is normal crossed with outward. This is the transverse component of prograde motion. A radial descent still has a separate outward channel.
- A purely radial orbit has no unique pole. The plan projects the Vela pole onto the local horizon, using the Z reference near that pole, consistent with the range's existing coast chart.

The active maneuver acquires its inertial vector from these axes on the scheduled flight tick. A wheel-equipped vehicle may turn first. A craft with only engine steering must spend propellant to change heading after ignition. No instruction teleports the vehicle, rewrites an attitude or automatically drops hardware. Empty tanks, isolated feed regions and disabled or unlit engines do not contribute to available propulsion. Stage and restart decisions remain with the pilot.

## Queue contract

Create a `core/maneuvers/queue.gd` instance for each controlled vehicle. The host retains its own physical spacecraft. Send requests with `command(craft, action, args)`. A rejected request leaves the plan intact and sets `reason`.

| Action | Data | Result |
| --- | --- | --- |
| `add` | `epoch_s`, `forward_mps`, `outward_mps`, `normal_mps` | Issue a stable ID and sort by time, then creation order |
| `edit` | The four fields and an `id` | Retime or revise that entry |
| `remove` | `id` | Remove a pending entry |
| `replace` | `nodes` array | Replace the draft atomically with fresh IDs |
| `clear`, `undo` | Empty | Clear the draft or undo a draft change |
| `arm`, `cancel` | Empty | Begin guidance or hand the physical controls back |

Arming is explicit. Editing during the preliminary turn disarms the plan and leaves its real attitude in place. A firing maneuver remains in progress when its future entries change. Cancel to interrupt the current impulse before clearing or replacing the full program. Completed and interrupted impulse records are outside draft undo. Completion of one entry arms the next. If an engine cannot produce thrust the feedback identifies the interruption. The pilot can revise the remaining plan and take over.

`view(craft)` provides detached entries, history, actual fuel access, rated thrust, wheel capacity and progress. The propellant margin uses the equivalent full-power exhaust velocity and rocket equation for the active propulsion pools. Divergent nozzles, fuel depletion at different times, changing pressure and powered steering can change the true cost. `advance(craft, seconds, observer)` reports ignition, cutoff and vehicle events to the same flight recorder. `snapshot()` and `restore(record, craft)` retain the draft, its undo history, spent impulse, active control interval and exact flight stamp. Restoration validates the candidate before adoption. The existing numeric wire envelope retains signed integers, partial ticks and double precision values.

## Physical execution

Commands are held on the craft's own flight ticks. A nominal 20 Hz guidance cycle shortens to a single physics tick near cutoff. The controller estimates a worst-case half-turn from current inertia, wheel torque and stored momentum capacity, with an additional 14 seconds of settling time. It slews toward the forecast direction with a rate controller and accounts for gyroscopic torque. The final setpoint is resolved again on the actual orbit. The pilot asks for finite pitch, yaw, roll, throttle and cutoff using the existing vehicle command API.

During powered steering the feedback approaches a projected pointing error of 0.0001 radians. It prefers a direct terminal nozzle correction when the predicted residual body rate is below 0.0005 radians per second or only the final physics interval remains. The throttle inverts the first-order spool response, with the physical cutoff command available to interrupt residual flow. Mixed propulsion uses a combined thrust and mass flow estimate. The flight solver always owns the realized impulse and propellant draw.

The measured impulse uses the change in accumulated thrust impulse, actual mass loss and the logarithmic mean mass over each control interval. To measure direction, subtract the endpoint gravity kicks and the rotational contribution of the shifting mass centre from the inertial velocity change. This is a vacuum maneuver estimate. Simultaneous aerodynamic loads, off-axis nozzles and contact can affect this measurement. The simulation includes those physical loads during rehearsal. Keep scalar impulse expenditure and the achieved vector separate, including when a turn costs additional fuel. The numerical correction target is 0.00005 m/s. A burn does not reset body spin at cutoff.

## Rehearsal and encounter

`estimate(craft, span_s, samples, companion)` builds an immediate geometric chart from ideal impulses. `preview` accepts the same arguments and an optional cancellation callback. It restores isolated physical vehicles and a queue and flies the program. The optional target starts at the same world instant and can have a different launch clock. The returned samples use relative `time_s` and absolute primary `epoch_s`. Positions and velocities remain three double precision SI values. The finite rehearsal includes fuel, flight events and the final osculating orbit. The editable chart and the live flight remain independent.

Between time-aligned samples the closest approach calculation fits cubic Hermite positions using both endpoint velocities. It checks endpoints and all interior stationary distances by splitting the quintic derivative at its extrema. This is an interpolation. Increase sampling around fast turns and close passes. A companion is projected from its current controls. Subsequent independent pilot actions can change the encounter.

`rendezvous(craft, companion, departure_s, flight_s, cancelled)` treats departure as absolute primary elapsed seconds and flight time as the interval to the nominal matching maneuver. A zero-revolution Lambert solution selects the transfer plane nearest the departure pole. The calculation uses the dimensionless semiperimeter formulation and a parabolic series to avoid cancellation. Both vehicles then fly an isolated trial to the actual second cutoff. The observed position and velocity errors correct the proposed endpoint. The solver retains an improving candidate and reports the measured miss and cost. Numerical convergence aims for one metre and 0.003 m/s. A nonconverged intercept still exposes its measured residual for review. These are trajectory diagnostics. There is no automatic collision, docking or transfer. Reviewing a proposal never arms it.

## Verification

Run `godot --headless -s tests/maneuvers.gd` in the integrated engineering build. The suite compares circular transfer arcs against independent trigonometric reference states, checks interior approach minima, compares the finite forecast with an independently advanced flight and exercises three-axis engine steering without wheels. An active checkpoint resumes across unequal time partitions and must retain identical vehicle snapshots and event order. Invalid clocks, pointers, control anchors, body stamps, receipts and identifiers leave the prior program untouched.

The rendezvous example starts with two eastbound vehicles at radii of 1,800 km and 1,808 km, separated by 0.002 radians in phase. Departure is at 60 seconds with a 610-second transfer. After accepting the proposed pair, a separate run checks the measured propellant cost, range and velocity half a second after cutoff.

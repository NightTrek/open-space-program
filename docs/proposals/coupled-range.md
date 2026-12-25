# Two launches on one range clock

**Pending human review.** This proposal connects [the engineering range](flightline.md) and [the orbital docking solver](berthing.md) in the sandbox. It introduces no crew, credit, mission, permission or progression requirements. The proposed kit, controller gains and orbital starting conditions are editable examples. Hardware response and measured contact outcomes remain physical observations.

## Practice and live flight

For practice, prepare two fresh articles at the current range instant. Each optional design argument takes a portable `Plan.snapshot()`. An empty argument selects the corresponding kit design. The existing bench, named revisions and already flying craft are untouched.

```gdscript
var line = workshop.line
var practice = {"altitude_m": 290000.0, "inclination_deg": 27.0, "gap_m": 12.5}
if line.rehearse({}, {}, 2, 6, practice):
    line.berth("guide")
    line.advance_to(line.clock_s + 25.0)
    print(line.berthing().view().status)
```

Calling `line.rehearse()` alone starts Plover opposite Beacon House at 200 km above Vela with a 40 m gap. They use the normal Vela gravity and atmosphere model. The chaser's enabled monopropellant valves are available and control starts in manual. The optional initial conditions are those of `Pair.prepare`, including `activate: false` for a cold start. A local rehearsal keeps both physical articles, so a prescribed, externally supported receiver belongs in a standalone solver experiment. The two flights have independent launch IDs, frozen build records, stages and instrument histories. After separation they can keep flying, be copied back to the bench or be retired in the normal way.

To approach two existing primary vehicles, pass their stable launch numbers, then the two installed part numbers. Port zero selects the first exposed enabled collar. Either side can have previously separated stages. A live pairing takes both articles at their measured poses and places no starting conditions on them. A large separation, an unsuitable capture margin or missing thrust is visible to the pilot. Use the planner to bring distant ships near each other before attempting final approach.

```gdscript
if line.pair_flights(chaser_id, receiver_id, chaser_port, receiver_port):
    var session = line.berthing()
    print(session.view().gap_m)
    line.berth("activate")
    line.berth("hold", {"gap_m": 6.0})
```

The optional fifth argument accepts controller `tune` and `activate`. Activation defaults to false on live flights, preserving which jets are armed. Setting it true requests enabled monopropellant thrusters on the chaser. The request is validated before either pilot is interrupted. Live engagement hands control of both vehicles to the approach, cuts controllable main thrust, neutralizes attitude inputs and records any interrupted burn. An ignited solid motor continues its physical burn. The receiver follows its own free trajectory and receives real contact forces.

## Ownership and handoff

`berthing()` returns the operation for either selected primary. `berth_ids()` returns the ordered chaser and receiver launch numbers. With a detached stage or an unrelated flight selected they return null and an empty array. Supply an explicit launch number to inspect a different pairing. The returned live pair is for observation. Route every operation through `line.berth(action, args)` and all time through `line.advance(seconds)` or `line.advance_to(range_epoch_s)`. Selection and display refresh consume no simulation time.

Several disjoint approaches may run concurrently. A launch can belong to one pair at a time because its primary has one physical trajectory. At each slice the range checks that the two references still identify their original primaries, no other flight controller owns them, and the fields can be compared. The chaser's slot executes the two-body update once. Both flights skip their ordinary primary update while advancing every detached body. Unrelated launches run normally. The range publishes the completed clock once.

The launch epochs can differ. The solver samples contact at the chaser's ticks and maps the receiver into its own launch age. Contact callbacks report the solved instant even when a time jump spans capture. The range mirrors each outcome in both histories, including releases issued between steps. Commands publish any remaining log entries exactly once.

| Action | Result |
| --- | --- |
| Inspect hardware, switch focus, edit an unarmed maneuver | The approach retains control. |
| Issue `berth("manual")` or manual docking inputs | The chaser stays in relative flight. |
| Issue `berth("release")` after lock | The separation spring gives both craft their physical drift. The approach remains available. |
| Issue `berth("end")` while unlatched | End relative flight and hand both primaries back to independent control. |
| Start valid launch guidance, arm a maneuver, steer directly, stage or request ordinary manual control | The unlatched approach ends before the accepted command takes control. Failed requests leave the pairing unchanged. |
| Retire a participant | An unlatched approach ends first. The other launch and every unrelated flight keep their own identities. |

An attached assembly needs physical release before separate flight or retirement. The two vehicles may enter a new sphere at different instants. Live pairing uses the same common-frame conversion as the preview, including during that crossing. A synthetic rehearsal without a known translation can still pair ships that share the same local environment. Guidance, inspection and shared control continue across this interval. A locked assembly changes gravity at its combined mass centre. Both logs record the same passage at their respective launch ages. The [contact model](berthing.md#crossing-a-moving-gravity-boundary) describes these translations and their numerical resolution.

An absolute jump determines its end tick from the requested launch age before subtracting elapsed time. The solver advances to that integer boundary and carries the pending fraction separately. This avoids adding or dropping an entire physical step after a long warp.

## Persistence

Existing version 1 records upgrade in launch order. Independent workshops keep version 2. Once a range has held an approach it writes `vela-workshop/3` and `flightline/3`, including the explicit `berths` array even after the last approach ends. Each entry holds `primary_id`, `target_id` and the compact `session`. Both bodies live only in their normal flight slots.

Read into an isolated candidate. Resolve the saved numbers to distinct, existing, singly owned primaries. Reconstruct the physical pair against those exact bodies. Match both launch histories, the start-age offset, activation and closing markers, ordered controller transitions, contact times and current lock state. Fresh articles begin with `In formation` and a matching rehearsal entry. Regular live approaches use a separate begin entry. A missing session with open logs, duplicate owner, stale pose or mismatched joint fails the whole load. A historical log remains readable after an independent partner has retired. This is consistency validation of measured checkpoints. It cannot authenticate the full provenance of a hand-edited history.

Each flight checks the parent and destination of its gravity events, including the frame inherited by a detached branch at separation. Both surviving partners must agree on every common event and all gravity changes while locked. Before capture and after release their crossing histories are independent. If an experiment requests a custom gravitational parameter, each article records `trial_mu` in m³/s². That record identifies one local two-body trial using the original geometry and gas settings. It cannot acquire an invented Atlas crossing. The normal Vela rehearsal needs no additional field.

## Reproduce

Run `python3 tools/check.py --suite coupled_range --phase-timeout 0`. The test exercises direct pairing with a released booster, two concurrent approaches across a half-tick launch offset, independent pilot takeover, frame changes, damaged saves and a fresh workshop trial. In the trial, an unrelated powered vehicle follows an independent reference. The pair resumes from disk at a fractional tick, agrees with uninterrupted flight after uneven clock batches, coasts through a 3,130 s jump, releases and flies independently. Existing `flightline`, `range_records`, `guided_burns` and `guided_flight` suites cover independent control and older records.

Run `python3 tools/check.py --suite coupled_rotation --phase-timeout 0` for concurrent propulsion and rotation. Two free vehicles execute opposite [finite maneuvers](maneuvers.md) with separate kerolox and monopropellant receipts. A second pair approaches a receiver with side-mounted ballast and sonar. Pilot commands put the receiver into a rolling, pitching and yawing motion before handover. The same saved instant also exercises a recovery where the two powered flights interrupt their burns and dock with each other.

For the rotating pair, the checks track angular momentum and rotational energy about the moving mass centre. The orbital contribution is the reduced mass times the cross product of relative position and relative velocity. Each hull contributes its transformed rotational momentum and stored flywheel momentum. Across release, the test compares each hull's measured velocity and spin change to the same contact impulse at the two real attachment offsets. It verifies conservation of both momenta, the energy supplied by the separation spring, continuity of attitude and position, two independently propagated free trajectories and a second capture. These trials use the existing actuator and contact models without a new approach rule.

Run `python3 tools/check.py --suite coupled_recovery --phase-timeout 0` for exhaustion and rescue. The first chaser has just 14.15 g of monopropellant. Its flight log must record the instant of depletion, even when an advance spans it. The test integrates the separate valve responses to confirm the recorded time, then puts the other craft in charge of the approach. A second fixture checks the receiver's fuel event before and after a joint locks. No tank receives propellant during the rescue.

The same suite launches one participant partway through the other's tick. It compares a single advance against a restored run that pauses between those two tick boundaries. One case places the receiving ship in orbit for over two hours before the chaser arrives. Both flight records must match exactly, and the logged time must reproduce the receiver's consumed mass from its valve response. This checks separate launch clocks without changing either body's time step.

The `coupled_passage` phase places newly constructed test articles on a known inclined flyby. It compares a single Vela–Skein–Vela warp against checkpoints at entry and near 71 km altitude above Skein. An alternate run opens the joint near closest approach and measures two distinct exit times. Further cases cover approach across two frames under manual or guided control, a latch at the boundary, a solid motor firing through the transition, two nonzero launch epochs 0.0625 s apart, retired IDs, isolated playback and corrupted frame logs. The test placement is a fixture. Pairing live flights never changes their starting poses.

The `coupled_escape` phase starts a pair at parabolic escape speed from Vela. It compares the recorded boundary time against Barker's equation and checks that one four-day warp and a resumed passage give identical records before separation in the stellar frame.

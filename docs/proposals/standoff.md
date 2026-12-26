# Transfer to a moving collar

**Pending human review.** This is an optional rehearsal in the [orbital range](coupled-range.md).
The pilot chooses the two articles, the free collars, a departure, a flight duration and a distance
ahead of the receiving face. The rehearsal can produce two ordinary [maneuver nodes](maneuvers.md).
Only a subsequent player command arms a plan or begins a [close approach](berthing.md).

## Host contract

```gdscript
const Standoff = preload("res://core/berthing/standoff.gd")
var plan := Standoff.solve(lead.bodies[0], receiver.bodies[0], 2, 2, 60.0, 210.0, 48.0)
```

In this example each flight has an exposed collar with local part ID 2. Departure is at 60 seconds
of chaser age. The second burn is scheduled 210 seconds later. The selected chaser face should
arrive 48 metres along the receiver's outward normal with the velocity of that rotating point.
Zero part ID selects the first enabled, unoccupied collar. Zero distance selects the receiving
face itself. A distance ahead is a finite nonnegative length with no maximum set by this feature.

The optional eighth argument is a cancellation callable. For a worker, take both snapshots together,
restore two private vehicles and attach their original immutable gravity references. Keep the two
launch IDs and the source revision with the request. Discard a result after the vehicles, their
controllers, the time or the selection have changed. The solver forecasts the receiver's present
controls held throughout the transfer. An independent controller can issue new commands the solver
cannot see. A host should indicate this uncertainty before offering a transfer.

On failure, display `reason` and keep the player's draft and controls intact. On success, present
the following detached data for inspection.

| Field | Meaning |
|---|---|
| `primary_port`, `target_port`, `gap_m` | Resolved local part IDs and requested standoff |
| `nodes`, `history`, `fuel_kg` | Proposed commands, measured trial receipts and chaser propellant spent |
| `available_mps`, `thrust_n`, `usable_kg` | Initial budget, net active thrust and accessible propellant |
| `converged`, `trials` | Whether the best measured intercept met the existing maneuver tolerances and the trial which produced it |
| `distance_m`, `speed_mps` | Position and velocity errors at the requested moving point |
| `position_m`, `velocity_mps` | The point itself in the chaser's arrival gravity frame |
| `arrival`, `closure_mps` | Actual collar geometry, alignment, gap, relative motion and signed closing speed as in the paired display |
| `cutoff_s`, `epoch_s`, `receiver_age_s`, `world_epoch_s` | Chaser age at final cutoff, both ages at handover, and the common range time |
| `same_frame`, `sample_skew_s` | Whether the two gravity frames agree and receiver sample time minus chaser sample time |
| `chaser_state`, `receiver_state` | Exact independent `Craft.snapshot()` records at the reported handover |
| `guidance` | Post-transfer propellant and jet authority, wheel torque, moment estimate and equipment notices |

Use the two arrival states only for preview. They carry the local frames and can be restored on
private craft with the original references. No arrival pose is assigned to a live flight. The
following operations illustrate **separate** player choices on a matching range with the chaser
primary selected. Check each boolean and `line.reason` before proceeding.

```gdscript
line.burn("replace", {"nodes": plan.nodes})
line.burn("arm")
line.advance_to(plan.world_epoch_s)
line.pair_flights(lead.id, receiver.id, plan.primary_port, plan.target_port)
line.berth("guide")
```

Recheck the live frames, active pilots and burn receipts before binding. Existing paired controls
provide manual translation, braking, hold, retreat and release. A transfer can end with significant
pointing error. The pilot still has to align the craft, decelerate and meet the collar under thrust.
Close-approach propellant is additional to the transfer's `fuel_kg`.

## Physical calculation

For receiver face position **p**, velocity **v**, angular velocity **ω**, outward unit normal **n**
and distance **d**, the point is **p** + **d n**. Its instantaneous velocity is **v** + **ω** ×
(**d n**). The face velocity already includes rotation about the receiver mass centre. The first
Lambert arc assumes opposed faces and subtracts the chaser's corresponding arm. Each subsequent
correction uses the real chaser face at cutoff, including its rotated lever arm, angular rate and
the changed mass distribution after firing. Center-to-center distance cannot substitute for either
of these measurements.

The existing rendezvous search accepts an optional callable with arguments `actor, visitor, age_s,
measured`. All vehicles it receives are isolated. For the seed it supplies a target position,
velocity and environment. For each measured arrival it receives the actor exactly at the second
cutoff and an independent visitor from the initial instant. It returns the signed position and
velocity corrections and arrival metrics. The normal search with no callable retains its original
mass-centre target. Only the chosen standoff trial serializes the two handover snapshots.

The queue recognizes completion while advancing beyond cutoff. The reported handover falls inside
the first post-cutoff solver step. With equal frequencies the sample is chosen inside the overlap
of the chaser's step and the nearest independent receiver step. This avoids rounding one vessel back
a whole step when converting a large world time to two different launch ages. The measured samples
can still differ by up to half a tick. The report exposes that skew and uses the same discrete poses
that a live approach would receive. Standalone craft without gravity references use the chaser's
age as the common clock and preserve the original difference in ages.

## Evidence and limits

`python3 tools/check.py --suite standoff --phase-timeout 0` flies two independent workshop launches
17.0375 seconds apart at a nonzero world epoch. One rehearsal uses the stock Plover's opposed
monopropellant bank to transfer to a rotating Beacon House 1,500 metres higher. A wire checkpoint
during ignition must reproduce the predicted snapshots and the exact burn receipts. The test
then uses the normal pilot to align, lock, restore the joint, release and resume independent flight.
Separate cases exercise interrupted planning, invalid selections, unavailable thrust, inadequate
propellant and an encounter where the receiver enters Skein's gravity during the requested arc.

In a heavier engineering trial the stock centre-targeted search put the chaser collar 4.67 metres
behind the receiving plane for a requested 48 metres ahead. Targeting the rotating face yielded
a 7.6-centimetre position error. The additional tank and motor changed the jet moment arms and
the vehicle still had substantial pointing error after 100 seconds of final guidance. The advisory
estimates the maximum torque induced by projecting each full cardinal translation onto the enabled
jets. It compares that torque to installed wheel capacity. Allocation, stored wheel momentum and
pilot commands affect actual performance. This comparison never disables a maneuver.

The planner searches a single Lambert arc with finite engine execution. It does not search for a
better launch window, certify hull clearance along the arc or guarantee a capture. A best intercept
can miss. The existing position and velocity convergence tolerances only label the result. A failed
fuel budget or incompatible endpoint frames return an explanation. The system leaves manual flight
and alternative plans available.

## Live controls and checkpoints

**Pending human review.** In **Flights → Pair flights → Plan approach** the editable defaults
are a 60 s departure delay, 210 s between scheduled starts and 48 m of axial clearance.
These describe one example with the practice craft. Every field can be changed. They
are independent of the pilot's contact envelope and of how far apart the two ships may fly.

The desk binds two stable launch IDs and their exposed part numbers. A worker receives
private physical states. Before accepting a result, replacing a draft or arming, compare
the selected primaries, launch epochs, clock and both sets of flight controls with the
source of that calculation. The active viewing selection can change without altering
the flight. Discard a superseded request when its worker returns. Replacing the draft
and arming it are separate commands. An independent pilot on the receiver can move the
target away from its preview. The display warns when the target has automatic control.

**Advance to handoff** asks the range to fly all vehicles to the rehearsal epoch.
**Pause** leaves the ordinary controllers in place. The pilot can return to the pair
selector and choose **Take control of both** at any time. A new rehearsal preserves
accepted commands until the player replaces them. Display state stays local.
Saving and restoring preserves accepted burns, spent propellant and working joints.
The forecast and its target time can be recomputed from a fresh pair of flights.

The exterior camera fits the projected corners of both actual hulls inside the space
between its upper readouts and the help line. The top and bottom have different
pixel heights. Their distinct perspective slopes determine the camera position.
Manual orbit, zoom and pan remain available.

Run the additional suites with `python3 tools/check.py --suite approach_plan`,
`python3 tools/check.py --suite approach_framing` and
`python3 tools/check.py --suite approach_day --phase-timeout 0`. In the production
journey, two practice ships disengage at 800 m. They fly independently, rehearse and
pay for two burns, hand off to the docking pilot and save during the final turn.
A fresh process completes capture, restores the locked joint and releases.

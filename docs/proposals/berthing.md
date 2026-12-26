# Orbital berthing in the engineering sandbox

**Pending human review.** This is a local engineering operation. The proposed kit, controller gains, spring model and numerical choices carry no launch permit, mission reward, damage threshold or campaign rule. The [range](flightline.md) and [maneuver planner](guided-burns.md) retain their own responsibilities.

## Run a rehearsal

Prepare a fresh trial from portable workshop plans or resolved assemblies. Either parameter accepts either format. The plans stay unchanged. The new articles keep the actual transforms, part numbers, staging order, enabled equipment and tank fills.

```gdscript
const Pair = preload("res://core/berthing/pair.gd")
var tug = Pair.Kit.blueprint(true).snapshot()
var receiver = Pair.Kit.blueprint(false).snapshot()
var session = Pair.new()
var initial = {
    "altitude_m": 290000.0, "inclination_deg": 27.0, "phase_rad": 1.37,
    "gap_m": 12.5, "activate": true
}
if session.prepare(tug, receiver, 2, 6, initial):
    session.command("guide")
    session.advance_to(25.0)
    print(session.view().status)
```

Port arguments are installed part IDs. Zero picks the first exposed enabled collar. The example uses Plover's nose and Beacon House's rear collar. `Pair.demo()` uses the front receiver at 200 km with 40 m of axial separation, a 1.6 m right offset and a 0.8 m downward offset. The initial pitch, yaw and roll errors are 3.2°, −4.1° and 7.5°. Set `right_m`, `up_m`, `pitch_deg`, `roll_deg`, `yaw_deg`, `closure_mps`, `right_mps` or `up_mps` to change those initial conditions. New trials start at age zero. The host chooses their range epoch.

`Pair.fittings(plan, port)` inspects a blueprint. `Pair.capabilities(craft, port)` reads a flying article. Both report the exposed `ports`, installed and activated jet counts, loaded monopropellant, connected usable fuel, flywheel torque, directional thrust in newtons and advisory notices. The optional port selects the frame for the authority report. A zero-thrust direction can still be approached by rotating the craft. The solver cannot draw through an isolated feed region.

`activate` defaults to true in a fresh trial. It opens only enabled monopropellant valves on the chaser. It leaves the main stages and separators alone. Turn it off to test a cold start. A live session can request `command("activate")` explicitly. The active RCS adapter issues separate demands to the ordinary rigid solver. Those nozzles have real offsets, response times, exhaust velocities and connected propellant tanks. Wheel control uses the installed torque and momentum capacity.

## Connect two live flights

Create a candidate pair and call `bind(lead.bodies[0], receiver.bodies[0], lead_port, receiver_port)`. Validation reads both actual poses and the exposed fittings in a common environment. It preserves current stage, fuel, position, orientation and launch ages. Failure leaves the previous session intact. Once accepted, hand both primaries over from their previous pilots before advancing any time. A passive target with its own immutable reference trajectory can instead be supplied with `{"prescribed": true}`. This uses a private copy of that craft. Contact reactions for the prescribed reference are borne externally. Only the free two-craft case conserves the closed pair's momentum.

The shared clock has exactly one owner for each body during a slice.

1. Keep two distinct stable launch IDs. Select the corresponding primary bodies. Recheck their identity when switching sessions, retiring a flight or reading a save.
2. Resolve a requested range instant to the chaser's age with `goal_s - lead.epoch_s`. Call `session.advance_to(age_s)` once. For continuous relative stepping the equivalent API is `session.advance(seconds)`.
3. Skip ordinary launch guidance, maneuver queues and direct `Craft.advance` on **both** participating primaries. Continue every detached body to its own flight age and advance each uninvolved launch normally. A prescribed copy belongs solely to the session. Its source may independently remain in the range.
4. Publish the shared range clock once after the slice. Update any visible display via `present(session, playing, issue)`. Display refreshes and focus changes consume no simulation time. Release changes the physical joint. The host still owns the choice to end the session and resume independent flight.

The supplied poses are simultaneous observations. The chaser supplies the physical sample boundaries for contact. The two vehicles consume the same whole physical interval. The receiver's separate launch epoch determines its age labels, including any fractional tick offset. Its elapsed tick differences relative to coast, thermal and support anchors stay intact. Otherwise a half-tick offset could step one vehicle alone and falsely open a 30 m gap at orbital speed.

## Crossing a moving gravity boundary

The [workshop host](coupled-range.md) supplies a launch reference for each flight. A standalone pair without those references stays in its configured local field. For an Atlas flight, a free approach crosses on the individual paths. A temporary adapter runs the chaser's translation valves with its ordinary field. The receiver samples its own field at the same physical time. A fractional launch offset changes the ephemeris sample and event labels together. No detached stage shares the temporary clock correction.

When one craft crosses first, the receiver's position and velocity are projected into the chaser's inertial frame at the last solved tick. Guidance includes the difference between the two origin accelerations from the circular ephemerides. A collision uses those common positions, velocities and lever arms. An impulse is a velocity change along parallel axes, so the resulting change can be applied to each actual craft in its own frame.

At capture, compute the combined mass centre and momenta in one frame. Select the gravity field at that centre even if the boundary passes through the hardware. The vacuum solver searches the whole retained centre trajectory for the first crossing, propagates the fractional remainder of the tick in the destination field, and continues the rest of the warp from there. A change of inertial origin preserves the joint offsets, spin, relative velocities and wheel momenta. With thrust, drag or contact, both assemblies first contribute forces in the same frame. The projected centre selects the next field at the end of that tick.

This uses the Atlas approximation of one active gravity source at a time. Passive crossings are timed on conics. Powered crossings and latch decisions resolve on physical ticks. Tidal forces from other worlds and deformation of the joint are outside this model. Earthlike gas defaults apply only to the initial Vela rehearsal and trials that inherit its local settings. The receiver and chaser return to independent trajectories on release.

## Commands and event time

| Request | Meaning |
| --- | --- |
| `guide` | Align the two frames, approach with a braking reserve and close at the configured contact speed. After a miss, steer around the receiver before approaching again. |
| `hold`, `retreat` | Maintain the requested axial `gap_m`. Omit it to hold the current gap or move clear by twice the sum of the port radii. |
| `brake` | Match receiver-relative velocity using the available nozzles. |
| `thrust` | Set any of `right`, `up`, `forward` on the chaser's port axes, in fractions of authority. |
| `turn` | Set any of `pitch`, `roll`, `yaw` about the body axes using the same signs as free flight. |
| `manual` | Clear the requested steering and translation. Nozzle flow decays with actual spool response. |
| `ports` | Select `primary_port` and `target_port` by part ID and return to manual control. |
| `release` | Discharge the separation spring at the joined faces and return to manual flight. |

Manual axis commands preserve unspecified manual axes and take over from guidance. Inputs are signed fractions from −1 to +1. Unknown commands, nonfinite values and unusable port selections return false and explain the issue in `reason`. An attached pair needs release before it can steer independently.

The detached `view()` gives two absolute face poses in inertial SI units. The relative axes use the receiving port. Positive axial gap is outside the receiver, positive closure decreases that gap, and positive right and up locate the chaser on that side of the approach sight. `brake_distance_m` assumes the immediate projected reverse acceleration. It is null if closing without reverse authority.

For drawing, use `view.a.center_m` and `view.b.center_m` for the two mass centres. Both arrays and both `position_m` collar centres are in the chaser's inertial frame. Each `arm` goes from the corresponding mass centre to the collar. The receiver's live solver position may still be local to another body, so the display should use these detached poses together.

`view().events` contains ordered `{kind, time_s}` records in chaser age. Control transitions include `Manual`, `Guide`, `Hold`, `Brake` and `Retreat`. Physical outcomes are `Missed`, `Rebounded`, `Locked` and `Released`. Consume the unseen suffix after each command or slice. The optional `advance` or `advance_to` callback receives `(kind, time_s)` for contact outcomes during that step. A release happens in a command, outside the step callback. Do not duplicate callback events when consuming the log. Add the chaser launch epoch for range time, then subtract the receiving launch epoch for a receiver-local event.

The optional third and fourth arguments of both advance methods observe the chaser and receiver separately. Each receives the physical solver's own `(kind, time_s)` in that vehicle's launch clock, including depletion within a tick. The range sends those events to the corresponding flight log. A common contact appears in both logs. An exhausted tank appears only on its owner, including a motor still firing after capture.

The workshop uses a common solver frequency. While approaching or locked under thrust, the receiver starts each physical step on the chaser's grid with the integer portion of the launch offset applied. Its callback adds the remaining fraction in seconds. A batch that stops partway through a tick can update the displayed age without changing the next physical event time. The first shared interval can straddle the receiver's launch. In that case the first possible logged age is zero.

## Checkpoints

`snapshot()` includes the two physical bodies. `snapshot(false)` is for a range file that already owns them. Save the two launch IDs, active operation data and any event cursor together. On read, rebuild the candidate range first. Resolve the saved launch IDs to distinct live primary slots and reject missing, retired, repeated or multiply controlled slots. Call `candidate.restore(data, lead.bodies[0], receiver.bodies[0])` for compact records. Save the private receiver itself for a prescribed orbit. In standalone use, `restore(data)` reads both bodies.

Atlas-backed stamps also include `launch_epoch_s`. A standalone restore builds private references. A range restore checks each stamp against the launch that owns the physical body. Older compact records can obtain their references from the host. A locked joint must name one common environment. An approach crossing a sphere boundary may occupy two known environments.

Restore checks the clock offset, mass and fuel, actuator state, equipment, local part IDs, collar poses, programmed commands and event transitions. A locked record must also reproduce its measured relative geometry, centre of mass, inertia tensor, wheel momentum and orbital state. Only after every validation succeeds should the host swap in the new range and its operation. An older range without an operation remains free flight. A corrupted operation must never silently become two freely flying vehicles.

## Contact model and limits of the approximation

The face centres and axes come from installed Haven geometry. The solver includes angular velocity at the contact point. It checks a swept plane crossing and measures lateral overlap. The smaller fitted capture travel loses margin to radius mismatch, lateral error and angular skew. A first-order spring reaches the configured fraction of the smaller axial load rating at full travel. The remaining stroke squared determines available capture energy. An impact beyond that energy rebounds with equal and opposite impulses at one contact point. A pass outside both discs transfers no impulse. The rebound accounts for the time left in the impact tick.

The latch retains measured pose and compression. It projects the two momenta into one free motion using the full transformed inertia tensors, the parallel-axis theorem and the actual wheel momenta. The lost kinetic energy is reported as dissipation. Vacuum translation uses the common centre's Kepler trajectory. General rotation uses midpoint steps with a nominal 0.002 radian angular scale. The simulation falls back to the physical solver at atmospheric entry or under remaining propulsion, then projects the updated momenta into the joint each tick. The two ordinary contact and heat models remain separate. The model omits mutual hull collisions away from selected faces, shielding between the two assemblies, a shared deck restraint and automatic structural failure. No propellant moves across the joint.

The editable `tune` dictionary defaults to 10 Hz control, 1.65 s positional response, 0.45 s velocity response, 0.9 s attitude response, a 0.46 braking fraction and 0.12 m/s requested final approach. The soft buffer fraction is 0.0015, normal restitution is 0.22 and spring energy is 8 J. These are engineering examples awaiting review. Positive controller times, finite dimensions, nonnegative energy and passive restitution from zero to one express the model's units and physical domain. The 16-pass bounded thrust allocation and time-step choices affect numerical accuracy. They impose no maneuver count, play time or travel-distance limits.

Run `python3 tools/check.py --suite berthing` for the mechanical checks and `python3 tools/check.py --suite berthing_ui` for the [display and pilot controls](berthing-ui.md). The tests include analytic impulse and propellant, isolated feeds, a 240 m/s swept crossing at 60, 120 and 240 Hz, off-centre angular momentum, recoverable overshoot, fresh and live flights, damaged records, atmospheric entry and a 3,130 s coupled coast.

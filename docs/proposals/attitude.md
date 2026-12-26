# Attitude assistance for sandbox flights

**Pending human review.** Opt-in pilot assistance for a free rigid body. The steering defaults and indications below are provisional. They do not set vehicle strength, change part specifications, grant impulses, require crew or restrict what a player can fly.

## What the pilot selects

The nose is local +Y and dorsal is +Z. Positive commands pitch around +X, roll around +Y and yaw around −Z. The inertial quaternion is always XYZW. `hold` records the current orientation or an explicit unit quaternion. `prograde` and `retrograde` track ±velocity relative to the current gravity centre. `radial` and `inward` track ±position. `normal` and `antinormal` track ±(position × velocity). `target` tracks another primary's centre of mass by stable launch ID, without intercept commands.

With roll locked, dorsal points toward projected radial up for velocity and plane headings and toward projected negative velocity for radial headings. A sightline transports its previous dorsal direction through the shortest pointing rotation. Vertical flight uses this fallback when projected up vanishes. The optional roll angle twists that reference exactly once. Free roll drops the axial angle and rate request. A vanishing direction cannot define a new heading. Losing it later hands steering back to the pilot and continues the physical clock.

## Integration and custody

Construct `core/attitude/controller.gd` per primary. Only one steering owner may issue a stick or advance that body. The range selects the current primary and coordinates ascent, berthing, maneuver and manual handovers.

- `engage(craft, mode, options, target)` validates before replacement. Options are `roll_deg`, `roll_lock` (default true), `jets` (default false), optional `attitude_q` for hold and required positive `target_id` for tracking. No physical change occurs until a positive advance.
- `advance(craft, seconds, observer, sample)` integrates only the primary. Keep recording real solver events through the observer. Use the same method with zero seconds after `finish_interval` to synchronize its save phase. Automatic release exposes the exact solver age in `released_s` before integrating the rest of the jump. This transient field resets to −1 on engagement, external cancellation or restore.
- For target tracking, clip the world step at the earliest `flight.epoch_s + pilot.next_sample_s(craft)`. Before moving any primary, collect `Controller.tracker(craft, target)` for each due tracker and pass that callable as its sample. A capture holds detached position and velocity for one specific chaser tick. An age whose large launch epoch would round down to the previous solver tick advances to the adjacent representable world instant. Non-target modes schedule themselves and return infinity for the external boundary.
- Call `refresh(craft)` immediately after throttle or staging. Neutralize steering before separation or on detached hardware so fragments do not keep the primary's stick. The pilot remembers measured fuel use across a changed stage meter, re-evaluates hardware and displays an advisory after an authority change.
- `manual(craft, axis, value)` validates the incoming stick or damping value before taking over. `cancel(craft)` releases independent valves and clears stick and damping. Neither changes throttle, wheel momentum or motor spool.
- `snapshot()` returns an isolated numeric tree. `restore(data, craft)` validates the schema, command, mounted actuator IDs, valves, solver stamp, staged mass and meter against the already restored body before accepting ownership. Historical `{}` is inactive. The host checks target existence, distinct IDs and exclusive ownership after reconstructing the range. Restore the exact numeric envelope to preserve round trips.

## Controller and limits

All math is in SI. The short quaternion error and target angular velocity set a rate request. The orbital reference uses central gravity for velocity headings and orbital angular rate for radial or plane headings. Sightline angular velocity is `(offset × relative velocity) / |offset|²`. A target in another gravity frame first translates through its gravity adapter. Fractional launch offsets use a first-order velocity correction between solved ticks. Powered acceleration, a changing orbital plane and aerodynamic disturbances are corrected by later feedback.

The provisional cadence is the nearest integer tick interval to 20 Hz. Heading and rate gains default to 2/s and 6/s, reduced for coarse integration. Commanded speed uses the smaller of proportional correction and a braking estimate `sqrt(2 × 0.68 × available deceleration × absolute angle)`. The 0.68 factor reserves braking margin. The torque request uses the full inertia tensor `I α + ω × (I ω + h)`, including stored wheel momentum `h`. The real solver handles mass flow and all attitude changes.

The controller projects the request onto the three joint stick responses with a bounded conjugate-gradient solve. Wheel storage is projected onto the installed momentum sphere. Gimbal estimates use the active throttle, pressure, lever arms and integrated spool response. With jet control selected, already lit monopropellant valves replace their common throttle channel while the main engine throttle stays unchanged. A projected least-squares solve uses remaining moment demand and a translation penalty with length scale one tenth of the longest jet arm. A lone outlet can therefore move the craft sideways. The standard per-mount solver charges the actual connected tanks, including spool decay and sub-tick depletion.

`view(craft, target)` returns a detached projection. The signed triples use pitch, roll, yaw order. `positive_nm` and `negative_nm` are one-axis incremental estimates about the neutral bias for the next controller interval. They cannot generally be commanded simultaneously. `request_nm` and `command_nm` compare the current desired and estimated actuator moments. `used_kg` includes all propellant burned while steering, including deliberate main thrust. Nozzle deflection under an independent jet command, rotor clipping within the interval, mixed-feed cutoff and changing centre of mass may shift actual torque from the preview. Neither translation cancellation nor pointing convergence is guaranteed for asymmetric or saturated layouts. The tracking label uses 0.0001 rad and rad/s for display only. It never switches off feedback.

`bias_nm` is the projected moment at neutral stick and independent jet demand, including unsteered main thrust and the current spool-down response. Add it to the signed incremental limits before comparing them with a total commanded moment.

## Flight instrument

`client/attitude/view.gd` renders the front hemisphere of an orthographic unit sphere. Each screen ray intersects the sphere at local `[x, sqrt(1 − x² − y²), −y]`. Dot products with the local radial, east and north vectors set spherical latitude and bearing. The grid moves under the fixed white nose. The blue rim triangle marks local up, the mint diamond shows the desired direction and the amber circle tracks gravity-frame velocity. A chevron at the edge denotes a direction behind the vehicle. Pitch and bank describe the local horizon. Signed steering errors on the right use body axes and can differ from pitch and bank.

Choose a heading, roll and optional independent jet steering to inspect a preview. The current controller continues during a preview. Engage explicitly to hand over steering. Applying damping returns to manual control. Space requests play or pause, the interval field and Advance request a physical time step, and T or Escape returns to flight. The host owns the clock, active body and command validation. `client/flightline/attitude.gd` forwards only the selected launch ID for target mode. Inspecting separated hardware cannot issue a command to its parent.

## Numerical checks

Run `python3 tools/check.py --suite NAME --phase-timeout 0` for each suite.

| Suite | Evidence |
|---|---|
| `attitude` | A 10 N·m wheel with 5 N·m·s storage on a 100 kg cubic body reaches 0.30 rad/s. A 180° reversal unloads the rotor and conserves inertial momentum. Starting at 0.70 rad/s leaves 0.40 rad/s after saturation. Inclined orbit tracking, loss of a stage, a Plover workshop plan, manual override and rejected snapshots exercise real bodies. |
| `attitude_actuators` | The paired stock Darter outlets complete a 90° turn with 0.031731 kg measured consumption and under 0.001° final error. Startup impulse follows the first-order spool integral. The single jet translates and the gimbal-only reference cannot command axial roll. |
| `attitude_tracking` | Two powered-flight clocks at 120 and 96 Hz, distinct launch epochs near 10,782,000 s, 160 samples in eight seconds and two exact reloads reproduce both snapshots and the steering record under reverse iteration order. Final sightline error is about 0.0104°. A separate mixed-frame observation points from Vela toward a vehicle near Skein. |
| `attitude_ui` | Pointer and keyboard events on two actual workshop articles exercise the range adapter, a local test clock, preview isolation, signed torque bars, target identity, stale-owner rejection, handover and paused jumps. Add `--rendered` to capture four instrument views and verify sky, surface and shading. |
| `attitude_range` | Three sets of real launches cover controller handover, hardware release, jet demand records, current vehicle identity, retirement, docking locks and the order of tracking and release events during a fraction of a tick. |
| `attitude_day` | Three fresh sandbox processes exercise selection, actual valve use, tracking by launch number and manual takeover. The displayed angle is checked against the dot and cross products of the physical nose and target vector. |

## Shared records and boundaries

The physical layer owns `core/rigid/steering_authority.gd` and `core/rigid/steering_drive.gd`. A sampled wheel keeps the momentum at the instant of observation. Its predicted torque does not change as the live wheel fills. Gimbal estimates retain the pose and nozzle geometry. The dynamics adapter receives axis and valve demands. Only the closed-loop controller has a heading, reference direction or pointer to the next control tick.

The range owns target identity. It takes all due observations before stepping any vehicle to the next common boundary. A manual takeover, replaced pilot, retired target or vanished direction also ends the recorded ownership interval. Engagement during a fractional tick retains the command’s age if the first target sample is unavailable. The release time cannot precede the command.

A workshop with an active pointing pilot uses `vela-workshop/4` and a `flightline/4` range. The pilot stores a `vela-attitude/1` record. Flight controls, launch identity, fitted valve IDs, stamps, controller exclusivity and event history are checked on a fresh instance before a restored range replaces the old one. Older records have no pointing pilot. An inactive vehicle does not require the new field. Old builds cannot resume an active pointing session.

The flight deck, departure screen and attitude instrument obtain the same current owner from the range. Previewing a heading leaves the current controller in charge. An accepted steering command can end a free docking approach. A locked vehicle still shares motion with its partner.

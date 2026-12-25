# The cooperative carrier trial

**Pending human review.** This is an optional sea-deck flight exercise for [SIM-01 through SIM-04](../03-flight.md) and [journey E3](../10-verification.md). Performance observations and the example controller settings below are provisional. They impose no general speed, vehicle mass, route, time, fuel reserve, weather, approval or pilot qualification rule. The [human review record](../constraint-review.md) governs any proposal to introduce consequences.

## Flying the trial

Cairn needs to send a half-tonne consignment to Shoal. The amphibious aircraft carries a separate 120 kg detachable research module. Alder is an alternate receiving deck. The three deck centres in the authored trial are (0, 0, 8), (5600, −1800, 8) and (6900, 1300, 8) metres in a local tangent frame above Vela's sea. The example decks are 520 m long and 68 m wide. Positive X points along the departure run.

The [aircraft](../../core/aviation/aircraft.gd) owns the flight. Its `configure`, `command` and `restore` methods return a boolean and give a rejection explanation in `reason`. Pass seconds to `advance`. The optional observer receives a physical event name and elapsed aircraft seconds. Controllers and rendering can read `state` or take a detached `snapshot()`.

```gdscript
const Aircraft = preload("res://core/aviation/aircraft.gd")
var carrier := Aircraft.new()
carrier.configure()
carrier.command("guide")
carrier.advance(45.003)
var saved := JSON.stringify(carrier.snapshot(), "", true, true)
var resumed := Aircraft.new()
if resumed.restore(JSON.parse_string(saved)):
	resumed.advance(135.0)
	if resumed.state.deck_id == "shoal":
		resumed.command("deliver")
		resumed.command("return")
		resumed.advance(210.0)
```

The example flight releases the brakes, rotates on the main wheels, retracts the gear, climbs and banks to intercept Shoal. The pilot lowers the flaps and gear, reduces speed, follows a descent path, flares and applies wheel brakes. Returning to Cairn uses a climbing turn and the reciprocal direction of the original strip. The ship is flown throughout. There is no assignment of a desired landing pose to the physical state.

### Controls

| Command | Effect |
| --- | --- |
| `guide`, `divert`, `return` | Fly the selected route, divert to Alder, or return to Cairn. |
| `destination` | Select a deck by index, starting at zero. |
| `easy` | Hold height, ground track and airspeed. A start on the deck initiates an assisted departure. |
| `height`, `heading`, `speed` | Set assisted targets in metres above sea level, clockwise degrees from +X, and m/s respectively. |
| `manual` | Keep current control settings and stop automatic corrections. |
| `throttle`, `brake`, `gear`, `flaps` | Direct normalized travel from zero to one. Gear and flap settings drive finite-rate deployment. |
| `elevator`, `aileron`, `rudder` | Direct signed travel from −1 to +1. Positive means nose up, right bank or right yaw. |
| `wind_x`, `wind_y`, `wind_z` | Edit a world-frame wind component in m/s. |
| `stall_demo` | Fly an intentional low-speed, high-angle manoeuvre and recover under guidance. |
| `fail`, `restart`, `glide`, `water` | Simulate loss of engine power, clear the demonstration fault, glide without power, or make a powered water approach. |
| `deliver`, `recover`, `jettison` | Transfer payload at a physical deck contact, transfer it to rescue on water, or drop the separate equipment. |

Direct flight controls replace guidance immediately. A pilot can intentionally exceed the suggested speed, bank or angle. Contact, fuel flow and lift follow the resulting motion. The `Stopped` observation uses a ground speed below 0.25 m/s for this display. It does not gate cargo handoff. The handoff reads current contact geometry and the physical payload. A second attempt cannot create a duplicate consignment. The local ledger distinguishes delivered and recovered payload, installed and jettisoned equipment, and burned and remaining fuel. No payment or global trade event is attached to these observations.

## Dynamics and reference frames

[Axes](../../core/aviation/axes.gd) uses double-precision scalar components. Local reference +X follows the launch axis, +Y points left and +Z points up. Body axes use the same handedness. A unit quaternion `attitude` in x, y, z, w order rotates from body to the local frame. Rates are body radians per second. Convert a simulation vector (x, y, z) into Godot coordinates (−y, z, −x). The corresponding render quaternion is (−qy, qz, −qx, qw). Previous position and orientation are retained for interpolation. In the display, positive pitch lifts the nose, positive bank lowers the right wing and heading increases clockwise.

Translation uses net body force transformed into the world frame and Vela's height-dependent gravity. Angular acceleration follows Euler's rigid-body equation with the gyroscopic cross term and principal inertias. Midpoint velocity and angular rate advance the pose. Quaternion propagation multiplies by the finite rotation for the step and normalizes. The 120 Hz clock keeps fractional ticks across commands and saves. A tank emptying inside a tick splits powered and unpowered motion. Thrust decreases with falling air density and increasing advance speed. A symmetric pair of engines has a combined mount 0.15 m above the centre of mass.

[Aerodynamics](../../core/aviation/aero.gd) samples [Vela's demonstration density](dynamics.md), subtracts local wind and adds the angular velocity at each panel. Two semi-wings at four degrees of dihedral, a horizontal tail, a vertical fin and hull drag contribute force and moment. The lift vector is perpendicular to each local flow and drag opposes it. The trial uses an illustrative lift slope of 4.8 per radian, a smooth loss of lift beyond 15° into a separated-flow curve, induced drag proportional to lift coefficient squared, extra flap and gear drag, and a smooth transonic drag rise. The estimated one-g stall speed is an advisory. Actual stall events depend on the local panel angle. Temperature uses a demonstration 288.15 K sea-level value and a 0.0065 K/m lapse through 11 km. The pressure and sound-speed estimates assume an ideal gas.

[Contact](../../core/aviation/contact.gd) resolves steering, rolling resistance, lateral tyre force, braking and spring-damper reactions at three wheel locations. The two main struts use 210 kN/m and 22.5 kN s/m each. The nose uses 110 kN/m and 12.6 kN s/m. Four samples on the twin floats integrate submerged volume, buoyancy, heave damping, planing and directional water drag. The trial assumes 1,025 kg/m³ seawater and 0.8 m of float depth. Water steering uses the aft samples. Gear transit takes 1.8 s and flap transit takes 2.4 s.

[The pilot](../../core/aviation/pilot.gd) controls the same actuators available to a human. It uses wind correction, a banked intercept, a climb and airspeed controller with pitch trim, a nominal 6.5% descent slope, and a flare with a decreasing sink-rate target. The intentional stall trial reduces thrust and raises angle of attack past 20°. Recovery first unloads the wing relative to the measured flow and regains speed before committing to a turn. In the engine-out trial the pilot glides toward a water flare. A loss of power during assisted ground departure instead commands braking.

### Editable assumptions

`configure(options)` accepts overrides of the values in `Aircraft.DEFAULTS`. These measurements are authored demonstration parameters, without manufacturer data or certification.

| Parameter | Default |
| --- | --- |
| `dry_kg`, `equipment_kg`, `payload_kg`, `fuel_kg` | 2,080 kg, 120 kg, 500 kg, 300 kg |
| `wing_m2`, `tail_m2`, `fin_m2`, `span_m` | 36 m², 7.2 m², 4.6 m², 16 m |
| `float_m2`, `drag_m2` | 7.2 m² waterplane, 0.88 m² hull drag area |
| `thrust_n`, `exhaust_mps` | 8,500 N combined static thrust, 46,000 m/s effective fuel-flow parameter |
| `inertia_kgm2` | Principal inertias (9,800, 12,500, 19,200) kg m² |
| `wind_mps`, `cruise_m`, `cruise_mps` | Calm air, 150 m above the receiving deck reference, 56 m/s |
| `decks` | Each has an id, name, centre in metres, runway dimensions and clockwise heading in degrees. |

This first model uses fixed mass centres and principal inertias, uniform adjustable wind, flat sea, stationary decks and local gravity. Mass changes act at the centre of mass. It omits structural breakage, detailed propeller blade loads, moving waves, hull-to-hull collision, thermal damage, independent propagation of discarded equipment and global terrain curvature. The guide is tuned for the authored trial. Arbitrary designs and weather can defeat it. Load, stall, wheel compression and displacement diagnostics impose no damage or insurance penalty.

## Evidence and review

Run `godot --headless -s tests/aviation.gd` for the [full suite](../../tests/aviation.gd). Optional phase arguments isolate the following traces.

- `-- air_controls` checks analytic pressure, drag, lift direction, rigid-body motion, buoyancy, force and moment signs, manual rotation and recovery, easy hold, a failed takeoff, fractional depletion and matching 30, 60 and 144 Hz input schedules.
- `-- air_delivery` compares a saved turn and fractional tick with an uninterrupted flight, then unloads the manifest and returns. In the calm-air reference the aircraft took off at 13.267 s, touched Shoal at 151.525 s and stopped at 156.525 s. It used about 14.05 kg of fuel. Those times are observations.
- `-- air_divert` exercises wind (−1, 1.5, 0) m/s, a deliberate deep stall, one recovery and diversion to Alder.
- `-- air_recovery` cuts power after 45 seconds. The crew jettisons the research module, glides to sea, recovers the supplies, restarts propulsion and taxis. The lighter aircraft accelerates on its floats, lifts off and lands on Shoal.

A future human reviewer could choose configurable per-airframe damage limits, retain advisory diagnostics only, or leave all consequences to manual interpretation. A mandatory shutdown or cargo-loss rule could invalidate intentional tests and emergency flights. Keep it inactive pending human review. To reverse any proposed consequence, preserve the measured loads, flight path and custody ledger and remove the consequence from command processing. Compare an intentional stall, an unpowered water recovery and an ordinary delivery before deciding.

**Human reviewer and decision remain pending.**

## Optional deck restraint and sea rescue

**Pending human review.** A marked stop is an observation. It is unsafe to silently freeze a free aircraft at that point. With a local wind of (−2, 5, 0) m/s the braked trial aircraft drifted about 0.59 m over 125 s. In the engine-out trial the empty aircraft was briefly marked stopped after sea rescue, then drifted about 60.5 m over the next 100 s. Fuel depletion does not imply rest.

- `command("secure")` requests an ideal deck restraint or a rescue tender at the actual contact. The rig arrests motion without displacing or reorienting the aircraft, closes the throttle, sets the brake and holds the current actuator geometry. An airborne aircraft has no such contact. The last world-frame impulse is stored as `anchor_impulse_ns`, equal to −mv. The body angular impulse `anchor_angular_impulse_nms` is −Iω. The rig supplies the reaction forces and absorbs kinetic energy. The prototype assumes a rigid support and omits tensile limits, rig travel and damage. Explicit arrest while moving can therefore be much stronger than a physical cable.
- `command("auto_secure", 1.0)` asks the guide to secure the aircraft at a guided stop. Pass zero to deselect. This is opt-in. The guide uses the existing parked indication, checks current contact and emits a `Secured` event at the actual tick. A pilot can disable it to observe continued drift. No general time, speed or weather restriction applies.
- `command("release")` hands the stationary aircraft back to manual control. Choosing a departure, taking manual control or changing an actuator also releases support. Cargo transfers, engine tests, wind edits and deck selection preserve the restraint. The crew can depart with a different mass. The force readouts from the last free contact describe that measured contact, excluding the rig.
- The flags `state.secured` and `state.auto_secure` are saved. A snapshot predating all mooring fields loads unrestrained, with automation off. A secured save requires a consistent stationary pose on a real contact. With external support there are no free degrees of motion. `advance` increments the integer clock in constant time and preserves fractional progress, even if the restraint is applied during the jump. Unrestrained aircraft still integrate every physics tick.

Run `godot --headless -s tests/aviation.gd -- air_anchor` to check a 500-day anchored interval under wind, release, actual takeoff, guided arrival, water mooring, impulse accounting, persisted assistance and compatibility. If human review favours elastic restraints or a crew-only operation, keep the custody ledger and event times while replacing the ideal support law. Compare ordinary landing, high-speed arrest and sea rescue before deciding.

# Rocket guidance at a chosen pad

**Pending human review.** Review the default bearing, the meaning of the compass near a pole and the coupled pitch and yaw response below. The feature adds no player limits on launch position, departure time, bearing, fuel, staging or target altitude. Flight tolerances in the tests describe the reference designs.

## What the pilot selects

The departure compass measures clockwise degrees from local geographic north. When a flight starts on an authored [launch pad](pad-kinematics.md), the pad bearing supplies the preset. Entering a bearing chooses that direction even if the rocket's clocking about its vertical axis differs. The vehicle then uses its installed actuators to turn.

A new departure from a different site uses the local horizon there. Its default is due east. A previously armed pilot continues to target its stored inertial plane as the launch site moves away. The active compass shows the current tangent to that plane.

## Host contract

The host pairs the pad with its own world. Pass the original pad only while the current primary matches the launch primary. The pad is the existing dictionary of latitude, east longitude and azimuth in radians. A new role for that dictionary does not change the [flight program checkpoint](relaunch.md).

- `Course.default_heading_deg(craft, pad)` supplies the preset for the Departure page. The answer is in degrees. An invalid frame yields `NAN`.
- `Course.resolve(state, heading_deg, launch_epoch_s, pad)` returns the intended initial tangent, normal, inclination and projected spin contributions. A null heading with a pad selects the preset. An unbound direct call still requires an explicit heading.
- `Computer.engage(craft, target_m, heading_deg, pad)` arms the same plane. It leaves the craft untouched until time advances. The pad is optional. Existing calls without a pad retain their previous defaults for atmospheric and airless flight.
- `Launch.sample(ship, pieces, program, target_m, bearing, pad)` shares the same local track between the heading display and the planned plane. The bearing is in degrees. The pad is optional here too.

The `vela-guidance/1` program keeps its existing nine fields. A resumed program uses the saved normal without resolving a fresh bearing from the pad. Existing controllers that demand saturated steering on two axes can take a different physical path after the correction described below.

## Compass and steering

[Course](../../core/autopilot/course.gd) samples the current ground position at launch epoch plus solved whole ticks divided by tick frequency. The pending fraction contributes no angular travel. At the selected site the body-fixed up vector agrees with the pad frame to its existing floating-point roundoff precision. Recovering a longitude from the very small equatorial projection near a pole loses precision. The guidance computer therefore uses the pad's authored east and north axes at that location. At the geographic pole itself it follows the zero-meridian convention of `Pad.frame`. Elsewhere the measured position determines the tangent basis. The date line is continuous in these vectors.

An unrestrained stand can accumulate a small position error as the rigid solver repeatedly integrates and resolves contact. On the Vela test at 45° S the unpowered rocket drifted 56 nanometres in seven seconds. For a grounded craft that has spent no fuel, the preset can survive the pad frame's rounding error plus one double-precision epsilon per integrated tick, while the two up vectors still give a dot product of one within the pad frame's precision. A locked vehicle uses the tick at which its anchor was set. This comparison affects only the suggested heading. The measured position, tangent, explicit course and active flight plane stay unchanged. The regression distinguishes a neighbour one centimetre away after a long hold and a site one metre away after release.

The computer rotates the chosen tangent into inertial axes and freezes the unit normal along **position** × **tangent**. Gravity, existing surface motion, atmospheric forces and actuator limits still affect the achieved orbit. The airless pilot compensates for measured transverse speed during the burn.

[Steering](../../core/autopilot/guidance.gd) scales the combined pitch and yaw request to the available nozzle cone. Previously clipping each command separately could turn a saturated 4:3 request into a diagonal. For the off-axis Dart trial below, the angle between the requested and measured orbital normals at age 5.129 s fell from 0.428° to about 0.00000014°. The rigid solver still applies the existing gimbal travel and thrust. No torque, impulse or fuel is added.

## Reproduction

Run `python3 tools/check.py --suite rocket_pad --phase-timeout 0` for the [geometry and flight cases](../../tests/autopilot/pad_bearing.gd). The catalogue Vela and Skein environments have zero spin. A separate tilted-spin fixture holds a rocket on a moving deck through 273.12890625 seconds to distinguish the launch epoch, solved epoch and pending fraction. It changes no catalogue entries.

Both stock design flights below start at world epoch 47,291.625 s. The 120 Hz rigid flight test saves the body and pilot through the wire format during powered ascent. A differently batched continuation must match the next state exactly. The restored flight then completes insertion and coasts for a full revolution with unchanged fuel.

| Vehicle and world | Launch latitude | Pad bearing | Selected course | Achieved low and high points | Total propellant spent |
| --- | ---: | ---: | ---: | ---: | ---: |
| Spire on Vela | 90° N | 42.375° | Pad preset | 149,971.98 m and 150,007.85 m | 22,779.35 kg |
| Dart on Skein | 89.999999° S | 203.5° | 253° | 120,017.92 m and 120,017.92 m | 1,474.85 kg |

The Spire total includes its released booster. The pilot uses ordinary staging during atmospheric ascent. Dart is explicitly staged before airless departure. The independent heading, authority, readings, flight and default-launch regressions run under `relaunch_heading`, `relaunch_authority`, `relaunch_readings`, `relaunch_frames` and `autopilot`.

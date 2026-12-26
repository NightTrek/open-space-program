# Following the selected runway

**Pending human review.** Review the compass convention, instrument behavior and the host handoff described here. This change adds no launch eligibility rules, site list, automatic staging, course restrictions or landing tolerances for players. The measurements below describe the test flights.

## Flying the strip

Select a position and true bearing for a horizontal rollout. The Runway page shows the strip bearing, nose heading and course over the moving surface. At rest the flight path has no direction. The course field stays blank at zero ground speed and after the pilot reports Parked. The pitch ladder and bank angle use the aircraft's own local horizon.

- **Circuit** follows the strip through departure and climb. Positive bank selects a right-hand circuit. Negative bank selects a left-hand circuit. Final and flare correct cross-track error against the same physical strip.
- **Cruise** starts with the strip bearing in the Cruise course field. Enter a different true course there to steer elsewhere after rotation. The controller tracks ground course, so nose heading can differ in wind. An explicit `heading_deg` takes precedence over the preset.
- **Approach** references the strip threshold and aim point. Editing one control leaves a saved target intact. Stage and manual takeover retain the existing [aircraft control behavior](aircraft-range.md).

## Host handoff

The [runway adapter](../../core/aeronautics/runway.gd) uses the [pad frame](pad-kinematics.md). The host supplies the selected flight's `pad` with `lat_rad`, `lon_rad` and `azimuth_rad` on its matching world. The angles are geographic latitude, east longitude and clockwise bearing from geographic north, all in radians. At epoch zero the equator's zero meridian points along +Y. North there is −X and east is −Z. At each pole the reference tangent is the one at longitude zero.

1. `Runway.from_pad(environment, pad)` calls `Pad.frame` at epoch zero. The resulting `up` and `forward` stay fixed to the body. The existing dimensions place the aircraft 76 m beyond the threshold on a 2,100 m by 68 m strip. The aim point is 270 m from the threshold. Invalid pad input returns an empty dictionary.
2. `Runway.axes(environment, site, epoch_s)` rotates that site by the world's spin at the requested absolute epoch. A mesh can use the returned inertial `up`, `forward` and `right` at the epoch of its visual pose. Right is forward crossed with up. The display uses the solved axes already in the pilot reading. The corresponding position is the pose at `craft.solved_epoch_s()`, including the launch epoch and excluding any unsolved fraction of a tick.
3. Pass the pad to both validation and engagement through `pilot.engage(craft, mode, options, pad)`. The display accepts `present(craft, pilot, playing, issue, pad)`. A direct instrument query uses `pilot.view(craft, draft, pad)`. The pad argument is optional at each boundary. Independent calls without a pad preserve the original equatorial, eastbound default. A host should avoid applying a departed world's coordinates to a new primary.
4. Supplied `options.runway` fields override the corresponding pad defaults. A complete saved target therefore stays valid even when it differs from the launch pad. The existing `vela-aeronautics/1` controller checkpoint stores the resolved strip and selected heading. Restoring it requires no new controller schema. After release the host supplies the launch pad for fresh manual observations.

Along-strip distance and positive-right cross-track displacement are orthographic tangent-plane projections in metres. The instrument subtracts Ω × **r** from inertial velocity before computing ground course. Pitch, roll and climb use the radial direction at the aircraft. Compass readings use the pad frame's existing floating-point roundoff convention at the poles and at the north wrap. A point on the far hemisphere cannot count as being over the runway. This local model assumes the same smooth reference sphere as the rigid solver. Long-range routing, terrain slope and obstacle clearance remain outside the instrument.

## Reproduction

Run `python3 tools/check.py --suite runway_bearing --phase-timeout 0` for the [geometry and flight tests](../../tests/aeronautics/runway_bearing.gd). Each Swift starts at epoch 751.25 s. The fixture uses Vela's environment with a tilted spin of (−0.00015, 0.00001, 0.00002) rad/s. The catalogue and world data are unchanged. The solver integrates at 120 Hz. Both flights restore a serialized aircraft and pilot mid-turn at age 63.0234375 s. A differently batched continuation must reproduce the exact pose, control state and readings.

| Rollout | Circuit | First wheel contact | Distance from threshold | Right of centre | Parked at age | Fuel spent by age 333 s |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 41.6° N, 179.987° E, 037° | Right | 318.092 s | 311.97 m | 0.165 m | 328.85 s | 23.299 kg |
| 56° S, 144.25° W, 271° | Left | 318.250 s | 310.00 m | 0.049 m | 329.00 s | 23.287 kg |

The event observer independently reconstructs the moving strip at first wheel contact. The pilot releases steering with the brakes set. Each vehicle remains supported by its three wheels without a ground restraint. No random seed, jump to a landing position or fuel grant is involved.

Run `python3 tools/check.py --suite runway_display --rendered --phase-timeout 0` for the [instrument journey](../../tests/aeronautics/runway_display.gd). It enters a different cruise course through the keyboard, activates the engine, transfers control, changes pad, checks the director against the solved aircraft and reapplies a saved equatorial target. The two captures show the northeast rollout and a westbound climb. The existing `air_data`, `aeronautics` and rendered `aeronautics_ui` suites cover historical defaults.

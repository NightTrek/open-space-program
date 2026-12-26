# One rotating surface for flights of different ages

**Pending human review.** This proposal concerns the clock used to observe a rotating world. It adds no gameplay limits, time quotas, body data, save fields or release gates.

## What went wrong

Two flights at the same inertial position and velocity at world time 7,850.5 s reported different longitudes. One was 24 seconds older. With a tilted spin axis, the old projections read −0.009228466 and +0.000370428 rad. The correct longitude was +3.141428329 rad. The vehicles agreed about the time to ground contact, yet their projected landing sites disagreed. Each instrument had been measuring the rotation since its own launch.

## Clock contracts

| Value | Meaning | Where it goes |
| --- | --- | --- |
| `Craft.launch_epoch_s()` | World time at vehicle launch, supplied by its gravity reference. Detached trials use zero. | The launch origin for `Coast.read(state, launch_epoch_s)` and `Course.resolve(state, heading_deg, launch_epoch_s)`. |
| `Craft.solved_epoch_s()` | Launch origin plus `tick / hz`. An unconfigured craft returns NaN. | The instant represented by position, velocity and attitude. Pass this value to `Ground.sample` for current observations. |
| `Coast.epoch_s` | Time in the input state, usually solved age. Raw samples without ticks use `elapsed_s`. | Maneuver times and controller comparisons remain in the original state clock. |
| `Coast.world_s` | World time of the first sample. | Terrain coordinates and the rotation of the reference surface at each projected point. |
| `Coast.read_at_epoch(state, solved_epoch_s)` | An explicit world time for an already dated sample. | Forecast legs that have both an absolute clock and a local maneuver cursor. |
| `Firing.record(samples, body, environment, ignition_s)` | Absolute world time of measured ignition. When omitted, the first sample supplies the time. | Local engine ticks still determine firing duration and interpolation. |

A partial tick represents pending integration. The range forecast subtracts that fraction from the range clock once. A coast begins at this solved sample. Each later leg receives the solved world time plus its offset from that sample. Patched gravity arcs already carry absolute time in `elapsed_s`, so their launch offset stays zero.

A pilot's lead time starts at the command clock, which includes pending time. Targeted descent uses the world time at release and touchdown to rotate the marked site. Published burn epochs and the touchdown receipt remain ages. Flight logs and launch-relative control inputs retain their original meaning.

At an exact geographic pole, undoing the world rotation can leave both equatorial coordinates at roundoff scale. In the tilted fixture this yielded a different arbitrary longitude at each pole. The map follows the local instruments and takes the zero meridian there. A one-metre displacement from either pole still resolves the eastern meridian.

## Physical flight and compatibility

The corrected release geometry exposed a brake-search failure in the inclined flight. Across one ignition tick the cutoff velocity crossed the requested value and moved closer to it while altitude briefly worsened. The planner retains its best replay and can use this measured velocity correction. Existing controller resolution, contact physics and propellant accounting are unchanged. The free descent without a marked site produced the same three burn nodes and 576.675 s touchdown as before.

The [targeted landing tests](../../tests/descent/target.gd) start from a 120 km orbit at launch epoch 81.25 s. Each proposed schedule runs again through the physical controller. The table shows first-contact measurements for those vehicles and epochs. Other flights can miss the mark or fail to find a landing.

| Orbit and surface | Target latitude and longitude | Surface miss | Impact speed |
| --- | --- | ---: | ---: |
| 32° inclination with rotation | 3.25° N, 4° E | 0.0161 m | 0.350 m/s |
| Polar orbit, stationary surface | 89.9° N, 179° E | 0.0102 m | 0.537 m/s |
| Equatorial orbit, stationary surface | 1.2° S, 179.9° W | 0.0098 m | 0.150 m/s |

Restoring a craft preserves the serialized inertial pose and age. Rebinding its original gravity reference restores the geographic interpretation. No extra offset belongs in the craft snapshot. Rebinding the same pose to a different launch time invalidates cached ground tracks, burn charts and landing reviews.

## Integration handoff

- **Flight range.** Rotate newly constructed pad poses using the launch epoch. Transform position, inertial velocity and attitude together while preserving vehicle-local rates. A restored pose already has its world orientation. Continued support motion uses elapsed intervals. The aircraft adapter can pass `craft.solved_epoch_s()` as the observation time to its runway reader.
- **Worlds.** The sky viewer interpolates the vehicle through its pending fraction. For the matching visual sample, evaluate the ground, pad, runway, light and companion bodies at launch origin plus interpolated age. Include the launch origin in the refresh key. Maps of solved states use the solved epoch. In the system atlas, each globe needs its own body's angular velocity at the cursor time. Preserve any active flight override for its primary.
- **Verification.** Use two craft with equal inertial samples, different launch ages, nonzero tilt and pending fractions. Compare ground coordinates, runway displacement, solar direction and the projected marker after switching observer, pausing and restoring. A nonrotating example alone cannot expose this defect.

## Reproduction

Run `python3 tools/check.py --suite site_time` for the navigation, maneuver and save checks. Run `python3 tools/check.py --rendered --suite site_displays` on a display to compare instrument transforms and the actual ground-track images. Equal world samples must match after an observer switch. Moving the world clock under the same inertial observation must visibly change the image. The `descent_target`, `descent_firing` and `relaunch_frames` suites exercise physical contact and orbital departure. The synthetic spin in the navigation fixture changes no published world.

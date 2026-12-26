# Comparing a forecast with a hypothetical coast

**Pending human review.** The [comparison adapter](../../core/astrodynamics/coast_comparison.gd) reads a detached prediction. It issues no maneuver, changes no fuel or flight state and cannot advance the game. Keep the comparison labeled as a diagnostic even when all three paths agree.

```gdscript
const Comparison = preload("res://core/astrodynamics/coast_comparison.gd")

# On the host, preserve the current prediction before it can be rebuilt.
var initial_key := prediction.initial_key()
var path := Comparison.snapshot(prediction, initial_key)
var target := frames.key("skein")
var settings := Comparison.defaults(path)
settings.forward_mps = -10.0

# On the worker, use only those captured values and a cancellation flag.
var result := Comparison.sample(frames, path, initial_key, target, settings, cancel)
```

The host owns selection, worker lifetime and stale-result checks. Pass the current [system edition](navigation-frames.md), frozen keys and a copy of the input settings. The snapshot retains solved, read-only Coast and Firing segments. Rebuilding the source forecast replaces those segments. Avoid calling `read` or `record` on a retained segment. The snapshot is only for this comparison. A prediction publishes its initial identity through [the forecast interface](../../core/astrodynamics/forecast.gd). Each snapshot retains that exact identity, including an empty key for isolated trials. The selected catalogue and any separate caller binding must match that edition and body. A name match or identical gravitational parameter cannot authorize a different edition.

## Inputs and times

`departure(path)` returns the outgoing state at the first scheduled impulse. A measured firing has duration and never qualifies as an impulse. `defaults(path)` suggests that exact start and the interval to the next burn or forecast end. Without an impulse it suggests the whole forecast. Preserve the underlying floating-point start when displaying rounded seconds. Even a small downward shift can select the incoming state. The chart retains each exact forecast boundary because adding a delay back to its start can round to the opposite side of an impulse.

| Setting | Meaning |
| --- | --- |
| `start_s`, `duration_s` | Select a timestamp in the forecast and a nonnegative coast duration. The diagnostic can continue beyond forecast coverage. |
| `forward_mps`, `outward_mps`, `normal_mps` | A hypothetical instantaneous velocity change applied only to the two new coasts. Forward follows the actual velocity, normal follows angular momentum and outward is forward crossed with normal. A radial or stationary state uses the existing local-axis convention. |
| `perturber_keys`, `frame_key` | A different target must be included among the measured masses. By default only that target perturbs the selected primary. The output frame defaults to the primary at the chosen start, including after a gravity transition. |
| `samples` | Regular observation count, initially 129. Endpoints, original leg boundaries and measured approaches are included independently. |
| `position_tolerance_m`, `velocity_tolerance_mps`, `time_tolerance_s` | Proposed local defect requests of 0.01 m and 0.00001 m/s, and a 0.00001 s event bracket. The [numerical model](restricted-coast.md) explains the separate cumulative estimates. |

The initial key identifies the first forecast leg. The adapter checks named gravity and physical radius against the solved forecast. All readings use the original `path.world_s` and an independent time offset. The lower-level propagator also accepts `epoch_offset_s` after its optional cancellation callback. At a chart point, `time_s` is measured from the forecast origin and `elapsed_s` from the chosen start. The rounded absolute `epoch_s` can repeat.

## Reading the result

- A [chart point](../../core/astrodynamics/comparison_points.gd) holds the restricted solution. Its `two_body` field uses the same adjusted starting state with only the initial primary. Its `forecast` field retains the original commands, measured firing records and gravity changes. It is empty outside forecast coverage.
- Each channel has display-frame position and velocity and simultaneous spacecraft-minus-target vectors, distance, altitude, relative speed and closure. Positive closure means approaching. The point also carries the target's position, velocity and radius. `separation_m` and `speed_difference_mps` compare the two hypothetical models. `forecast_separation_m` and `forecast_velocity_difference_mps` compare against the original flight.
- `closest` is the nearest measured state for the selected target. `contact` identifies the limiting body, which can differ. These records use body-relative vectors and include the corresponding chart `point` and the actual time bracket. A nearest endpoint alone does not establish a flyby.
- A complete result has `ok` true. A `collision` or `unresolved` surface result has `ok` false and retains measured coverage through `last_s`. Declined or cancelled jobs have no chart points. Always distinguish those statuses and check `warnings` and `warning_codes` for omitted physics, later commands, missing coverage and uncertainty.

## Evidence and decisions

The [Spire regression](../../tests/astrodynamics/comparison_spire.gd) flies to 150 km and requests the existing 120 km Skein transfer at 420 s. With only Skein's perturbation, the original impulsive departure intersects its spherical surface 5,003.242770 s later. A detached reduction of 10 m/s yields a closest altitude of 112,416.839 m after 5,482.740689 s. The independent RK4 reference differs by less than 2 mm. Two regular samples still retain the measured flyby and the original forecast's capture point. The range snapshot remains unchanged.

Human review is pending for the suggested precision, display density, chosen perturbing masses, velocity axes and wording of uncertainty. A later targeting tool would need to solve and validate each command against the chosen dynamics. This adapter makes no claim that a hypothetical coast can be flown with the present hardware or command schedule.

Run `python3 tools/verify.py --phase-timeout 0 --suite coast_comparison` and `python3 tools/check.py --phase-timeout 0 --suite SUITE` with `comparison_epoch`, `comparison_firing`, `comparison_guards` and `comparison_spire`.

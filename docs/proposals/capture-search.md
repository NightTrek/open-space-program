# Comparing physically rehearsed capture burns

**Proposal under human review.** This opt-in navigation helper works on the current three-command sibling transfers. It adds no automatic retries to flight and changes no map, world data, vehicle, save format, default planner, fuel allowance or acceptance threshold.

## When comparison helps

[Parking transfer](parking-transfer.md) solves for instantaneous impulses. The physical rehearsal then flies a cloned vehicle through ejection, correction and capture. Its ordinary capture solver adjusts the requested impulse by the full difference between measured cutoff velocity and local circular velocity. That step can overshoot when pointing, changing mass, engine response or the discrete cutoff tick affect the result. A smaller adjustment can improve the final orbit even after the ordinary solver stops.

The proposed comparison keeps the departure, correction and capture trigger fixed. It cannot rescue a missed encounter, inadequate thrust, an unbound nominal capture or a bad approach altitude. It compares local circularization, with no plane-change target. The chart and rehearsal still require the same gravity provider and an unmodified vehicle. A successful result describes the osculating orbit at cutoff. The long-term stability of a perturbed orbit would require a separate prediction.

## Navigation port

Use the current flight's absolute range clock in seconds. The rigid actor carries its moving gravity reference with launch epoch equal to the clock minus flight age. Commands and trace times refer to flight age. Check the planning revision before and after the worker runs. Clone the actor and detach any mutable inputs on the owning thread before dispatch. The existing worker can supply its mutex-protected cancellation callable.

```gdscript
const Search = preload("res://core/astrodynamics/capture_search.gd")

func review(copy: Search.Craft, clock_s: float, offer: Dictionary, cancelled: Callable) -> Dictionary:
    var scales := PackedFloat64Array([0.5, 0.75])
    return Search.refine(copy, clock_s, offer, scales, cancelled)
```

The example scales are trial inputs for this fixture. A caller supplies the order and search budget. Empty scales or other routes go directly to `Finite.refine`. The usual finite result includes `nodes`, measured `firings`, total `required_mps`, `fuel_kg`, `arrival_s`, both apsides and `converged`. Physical failure and cancellation return `ok = false` and a reason. No partial recommendation survives cancellation. The caller can display a measured trajectory with `Forecast.rehearse` and must independently handle any command adoption.

An opted-in successful result also includes `capture_search`.

| Field | Meaning |
| --- | --- |
| `baseline` | Physical measurement of the ordinary capture, with scale zero |
| `attempts` | Ordered observations for distinct nonzero scales tried before stopping |
| `selected_scale` | Chosen fraction, zero if the nominal capture was retained |
| `improved` | Whether a replay improved the score |

A valid observation contains `ok`, `scale`, `speed_mps`, `distance_m`, `periapsis_m`, `apoapsis_m`, `score`, `capture_mps` and `used_kg`. The last two physical costs refer only to the capture. Failed observations carry `ok = false`, the scale and a reason. An over-budget command is rejected before ignition. Accepted rows always come from measured trajectories.

## Proposed numerical choices

For the ordinary capture, let **r** and **v** be the body-relative inertial position and velocity at its exact cutoff tick. Let **t** be the unit tangent in its osculating plane pointing along the transverse velocity. The correction is **t** √(μ / |**r**|) − **v**. This vector includes the radial residual. Each trial adds its requested multiple of that same correction to the original inertial target, then resolves the new command in the measured ignition frame. Every attempt starts from a fresh clone of the same post-correction vehicle. The calculation uses actual propulsion and attitude control through the normal maneuver queue.

The speed error is the norm of the measured cutoff correction. The distance error is the larger absolute miss of the two apsis altitudes from the requested altitude. The proposed ranking uses the larger of speed error divided by `Finite.MATCH_MPS` and distance error divided by `Finite.AIM_M`. Smaller scores win. Ties keep the earlier choice. Additional attempts stop when both existing tolerances are met. Explicit scales can be negative or greater than one. Duplicate scales and the baseline scale zero need no replay.

These are proposed comparison semantics for human evaluation. The helper does not prescribe which gains belong in a user interface, whether to spend time on further iterations once convergence is reached or whether to prioritize propellant over residuals. A better score can still miss a tolerance. Check `converged` separately from `ok` and `improved`.

## Measured reproduction

The integrated test constructs a standard Dart in a circular 120 km parking orbit over Orra, with a starting clock of 10,782,000 s. It uses the current catalogue and samples 16 departure waits. The stellar correction is scheduled halfway across the nominal central coast to a 150 km orbit over Vela. The three-node input is the original detached impulse estimate from `ParkingTransfer.Result.rehearsal(current_revision)`. Using already shifted finite triggers as instantaneous impulses would apply ignition lead twice.

| Measurement | Cutoff speed error | Largest apsis error | Both original criteria met |
| --- | ---: | ---: | --- |
| Ordinary rehearsal | 0.042211415 m/s | 23.067789 m | No |
| Half residual | 0.020516675 m/s | 13.107956 m | No |
| Three-quarter residual | 0.018464596 m/s | 13.446425 m | Yes |

The half step was slightly better on altitude and missed the existing 0.02 m/s speed tolerance. The three-quarter step met that tolerance and the existing 50 m altitude tolerance. The independent physical queue spent 2045.431117 m/s and 3207.709164 kg. All three cutoff records matched the detached traces exactly. After a further 4500 s of coasting, measured apsides were 149995.943 m and 150013.446 m above Vela. The final replay and chart differed by less than 1 nm and 3 × 10⁻¹² m/s on this run. These small differences quantify internal replay agreement within one physical model. Astronomical accuracy depends on the underlying ephemerides and force model.

The complete rehearsal and its separate physical replay took about 92 CPU seconds and 220 wall seconds on a shared host in this run. Small burns with limited pointing authority can also take a long time. Use cancellable workers for interactive calls. The following focused commands use the existing watchdog option for CPU-intensive journeys.

```sh
python3 tools/check.py --phase-timeout 0 --suite capture_cancel
python3 tools/check.py --phase-timeout 0 --suite capture_trials
python3 tools/verify.py --phase-timeout 0 --suite capture_search
```

Together the suites exercise a fractional-tick radial pulse, bad budgets, duplicate or invalid scales, divergent trials, retaining a nominal command, partial improvements, reproducibility after different previous trials, early cancellation and cancellation during a later firing. No saved vehicle or random seed is needed.

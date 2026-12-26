# Atlas pass reports for human review

**Decision pending.** A [pass report](../../core/astrodynamics/pass_report.gd) collects relative observations for an optional atlas view. The [chart](pass-view.md) is a client of this calculation. No vehicle, catalogue or save is written by a report. The host chooses the active launch and target, starts and cancels worker jobs, and discards results from obsolete revisions.

```gdscript
const Report = preload("res://core/astrodynamics/pass_report.gd")

var result := Report.sample(frames, path, primary_key, target_key, peer, peer_offset_s,
    first_s, last_s, time_tolerance_s, distance_tolerance_m, plot_samples, cancel)
if result.ok:
    var plot: Array = result.points
    var turns: Array = result.events
    var nearest: Dictionary = result.closest
```

Use one [system edition](navigation-frames.md) and immutable forecasts. The first key identifies the primary at the start of the active prediction. With a null peer, the target key identifies the observed body. With a peer, the target key identifies its initial primary. Several vessels can have the same primary, so the host keeps their launch identities separate.

All offsets are seconds from `path.world_s`. Supply the peer's signed start offset on that clock. Preserve any known sub-tick difference separately when absolute epochs have rounded together. The requested closed interval clips to both trajectories. One shared instant gives an endpoint reading. The report returns `clipped`, `first_s`, `last_s`, `origin_s`, `date_origin`, canonical keys and a `target_kind` of `body` or `vessel`.

The optional zero-argument cancellation callback runs during search and chart construction. A declined request returns a reason, empty observations and a status of `invalid`, `no_overlap`, `unavailable` or `cancelled`. A successful request returns `ok` and status `ok`. Read the result after the worker finishes. The data rows belong to that result and can be shared by its lists.

## Reading the chart

`points` is ordered by its distinct binary64 `time_s` offsets. Plot `distance_m` against those offsets. `events` omits ordinary grid samples. Uniform sampling is optional. Exact extrema, interval edges, stationary stretches, unresolved windows, burn boundaries and gravity changes are retained even with two requested samples. Plot density never sets the search interval or solver precision.

Rows include simultaneous target-minus-observer `position_m` and `velocity_mps`, `speed_mps`, signed `closure_mps`, and the two primary keys at that instant. Positive closure means approaching. The rounded `epoch_s` can coincide for distinct offsets. Each `boundaries` item names an owner (`source` or `target`), a kind (`impulse`, `ignition`, `cutoff` or `transition`), and `from_key` and `to_key`. The point publishes outgoing velocity. Simultaneous events share one chart row.

| Row tag | Interpretation |
| --- | --- |
| `pass` | Resolved interior minimum of the forecast. Only these rows have `verified_pass` true. |
| `peak` | Resolved interior maximum. |
| `endpoint` | Edge of the overlap, possibly its nearest reading. |
| `stationary` | Known constant separation through `until_s`. There is no unique time of approach. |
| `unresolved` | A window with motion too small to separate or a turn whose bracket exceeds the requested precision. |
| `estimate` | A sampled best reading without a proven reversal, or uncertainty larger than the requested distance precision. |
| `boundary`, `sample` | A physical join or an ordinary plot reading. |

`closest` and `farthest` can be endpoints. `extrema` includes the interior turns, including ones with uncertainty. `stationary` identifies constant intervals. `windows` retains all terminal enclosures from the [relative solver](relative-frames.md). A window is resolved for display when it contains one isolated reversal, both ends are within the requested time tolerance of that turn and its range variation is within the requested distance tolerance. Remaining windows appear in `unresolved`. The numerical uncertainty allowance is reported separately. A verified forecast pass describes the modeled trajectory, including its firing interpolation. It does not guarantee a future observation after a new command.

## Evidence and open choices

A measurement to the actual primary on a Kepler ellipse has its minima and maxima at successive apsides. The [body adapter](../../core/astrodynamics/pass_arc.gd) supplies that sequence directly. At an impulse on an apsis the derivative of half squared radius is zero on one side. Its second derivative v² − μ/r determines the one-sided direction. An inward impulse can delay the pass. A zero or outward impulse at periapsis retains it.

The [worker test](../../tests/astrodynamics/pass_report_spire.gd) launches Spire, solves a Vela–Orra proposal, and compares impulsive and measured projections from departure through capture with independent native forecast readings. A separate complete scan including the parking wait recovered 1,313 turns and 657 passes in each case. With 257 requested samples, 0.02 s and 1 m tolerances, the impulsive and measured scans needed 81,580 and 81,716 worker polls and took about 19 s and 24 s on a shared machine. These figures are observations. Runtime depends on physical coverage, firing knots, requested precision and hardware. No maximum duration or sample count is imposed.

Run `python3 tools/verify.py --phase-timeout 0 --suite pass_report` and `python3 tools/check.py --phase-timeout 0 --suite SUITE` with `pass_report_guards`, `pass_report_orbits` and `pass_report_spire`. The tests cover three laps, sparse versus dense charts, late dates, exact impulse timing, two simultaneous readers, missing forecasts and cancellation.

Human review is pending for the wording of pass certainty, the choice of displayed interval and tolerances, and how to present unresolved windows. A viewer can offer a clipped interval with an explicit full-route option, or stream narrower intervals and reconcile their touching endpoints. The report makes no default duration or precision choice for that viewer.

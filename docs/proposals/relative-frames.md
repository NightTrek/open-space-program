# Relative tracks for human review

**Decision pending.** The [relative observer](../../core/astrodynamics/relative_frames.gd) compares simultaneous body and vessel states within one [navigation context](navigation-frames.md). The [pass chart](pass-view.md) consumes these tracks while the physical catalogue and flight journal stay unchanged.

## Reading a pass

Bind the observer once to the system edition and solved world epoch. For a live forecast, supply its initial primary at that instant. Its launch key might name a different body. Use the same observer for every track in the comparison.

```gdscript
const Motion = preload("res://core/astrodynamics/relative_frames.gd")

var observer := Motion.new(frames, path.world_s)
var ship := observer.forecast(path, primary_key)
var moon := observer.body(target_key)
var reading := observer.read(ship, moon, cursor_s)
var report := observer.extrema(ship, moon, first_s, last_s, time_tolerance_s, distance_tolerance_m, cancel)
if report.ok:
    var approach: Dictionary = report.closest
    var turns: Array = report.extrema
```

All intervals are closed. Enter offsets from the observer's epoch in SI seconds. The common interval clips to the physical coverage of both tracks. A coordinate observation outside that overlap returns an empty dictionary. Search errors and cancellation leave the result empty and carry a reason. The optional cancellation callback takes no arguments. `closest` accepts the same arguments as `extrema` and returns only the nearest reading, or an empty dictionary on failure.

| Input | Meaning |
| --- | --- |
| `body(key)` | Origin of the identified body in this edition |
| `forecast(path, initial_primary_key, start_s)` | Physical legs and measured firing knots of a Forecast. Omitting the offset uses the difference between the two solved world clocks. Supply the precise offset when that difference could be lost to rounding. |
| `coast(primary_key, curve, first_s, last_s)` | An independently solved Coast or Firing whose local clock starts at the first offset |
| `vessel(primary_key, first_s, last_s, split_local, acceleration_mps2, uncertainty_m)` | A smooth parent-relative provider. Its callback accepts the observer's epoch and time offset separately. The last argument defaults to zero. |

Use immutable, thread-safe data for the duration of a solve. A callback supplies finite scalar triples `position_m` and `velocity_mps`. Its acceleration bound is local to the supplied frame. Its position uncertainty covers interpolation and measurement. The caller certifies which frame and gravitational parameter generated a coast, and that each forecast leg ID belongs to this edition. The existing Forecast still constructs legs from Vela data. A custom catalogue can provide its own Coast or split-time trajectory. The adapter does not generate a new physical prediction or rotate inertial axes.

## Results and accuracy

`position_m` and `velocity_mps` point from observer to target, both expressed in the common nonrotating orientation. `source_key` and `target_key` identify the origins of the two local states. An impulse or frame change publishes its outgoing velocity at the knot. The incoming velocity remains available to the preceding smooth interval. Keep `origin_s` and `time_s` separate for later sampling. `epoch_s` is their rounded sum and `date_origin` describes simulation zero.

`distance_m` and `speed_mps` are magnitudes. Positive `closure_mps` means decreasing distance. Closure is zero at coincidence and when rounding or the stated uncertainty obscures its sign. The calculation uses the dot product of relative position and velocity to find reversals without dividing by a vanishing distance.

- `closest` and `farthest` include endpoints. Ties within the reported position uncertainty normally retain the earlier candidate. Proven shared-ellipse extrema take precedence over indistinguishable endpoint samples.
- `extrema` lists isolated interior turns ordered by time. Their `kind` is `minimum` or `maximum`. An endpoint or a better measured sample without a proven reversal has `interior` false.
- `stationary` retains known constant-distance stretches, including flat minima. The reading gives their onset and `stationary_until_s` gives the last offset. A level stretch has no unique approach time.
- `unresolved` records windows where additional reversals cannot be excluded. These can surround a detected turn. Each gives the time limits, minimum and maximum of the estimated range enclosure, and `variation_m`. `resolution_m` is the widest such range span. `uncertainty_m` reports the largest provider-plus-arithmetic allowance among the samples, separately. A successful report means the requested search ran. Review these fields before reporting precision.

The caller supplies positive time and distance resolutions for adaptive subdivision. Flat readings may leave a wide time window when all remaining distance variation lies within the requested distance resolution or numerical uncertainty. A smooth function with bounded acceleration can still hide arbitrarily small oscillations. This API makes no guarantee of enumerating all reversals smaller than the uncertainty or unresolved spans. Search work grows with the requested interval, precision and number of physical turns. There is no display-dependent sample limit.

## Why the timing is independent of the plot

[Arc construction](../../core/astrodynamics/relative_arc.gd) cancels shared ancestors by stable ID, adds the acceleration bounds of both motions and every unmatched origin, and accumulates the relative point and velocity with compensated sums. Equal gravitational constants alone never justify a common-force shortcut. A motion envelope can be complete even when a body has no fixed sphere. In that case relative observations work while encounter shortcuts remain disabled.

[Range search](../../core/astrodynamics/range_extrema.gd) examines one pair of smooth physical intervals at a time. For relative displacement r, velocity v and acceleration a, the derivative of half squared distance is r·v and its second derivative is |v|² + r·a. The acceleration bound A limits the position's deviation from its chord to AΔt²/8. This yields bounds on the second derivative, proving monotonicity on some intervals and strict convexity on others. Remaining intervals subdivide using the interpolation error for squared distance. The relative firing polynomial in a common frame is cubic, so the existing Hermite solver isolates roots of a quintic. A slope reversal across an instantaneous maneuver belongs to the maneuver itself.

The optional `fourth_mps4` bounds the fourth time derivative of position. The sharper [powered interval bound](../../core/astrodynamics/powered_pass.gd) uses this when accelerations almost cancel. For a circular orbit the exact magnitude is n⁴r. On an ellipse the conic estimate 2μ²/r⁵ + 24μv²/r⁴ and the maximum speed at periapsis give (26 + 24e)μ²/rₘᵢₙ⁵. A provider without this guarantee can omit the field and retain the acceleration-only search.

The optional fourth derivative also helps resolve a distant peak. Let g = |r|²/2 and let h be the interval width. The mean of g″ is the change in r·v divided by h. Its variation from that mean is at most h(3VA + RJ)/2 where V, A, R and J bound speed, acceleration, range and jerk on the interval. This follows by integrating the bound on g‴ = 3v·a + r·j from each point to the rest of the interval. For the Hermite coefficient k = h(v₀ + v₁) − 2(r₁ − r₀), the cubic jerk is 6k/h³. In every direction the interpolation error and its slope vanish at both ends, so Rolle's theorem gives a zero of its third derivative. A fourth-derivative bound S then limits the jerk error to Sh. Include the endpoint position and velocity allowances in k, and the slope errors in the observed change. If the mean still dominates the possible variation, g″ has one strict sign and g′ can reverse at most once. The two-launch journey resolves four peaks formerly left uncertain at the same requested precision. Missing fourth-derivative data leave the earlier conservative test in place.

For two craft on the same oriented ellipse let 2m be their smaller mean anomaly separation, 2h their eccentric anomaly separation and p the average eccentric anomaly. Then m = h − e cos(p) sin(h) and squared separation is 4a²[sin²(h) − (h − m)²]. The extrema of h occur at p = 0 and π. When the craft are widely spaced there can also be two maxima away from the apsides. Their h solves h − sin(h)cos(h) = m, with cos(p) = cos(h)/e. This monotone scalar equation and the symmetry about each apsis give the complete sequence per revolution.

## Evidence and open decisions

[Physical comparisons](../../tests/astrodynamics/relative_frames.gd) exercise coincident inclined twins with opposite velocities, a 31 m pass between different moving frames, a 125 µs event at 2⁵³ s and six turns between the endpoints of one 120 Hz tick. [Forecast controls](../../tests/astrodynamics/relative_forecast.gd) include two measured firing paths, a reversal at an impulse and a Vela–Skein–Vela flyby. An eight-second path following Skein at fixed offset needed 9,219 probes using the acceleration bound alone and 13 with the circular fourth derivative. The remaining range span was 0.747 µm for a requested 1 µm resolution.

[Symmetry controls](../../tests/astrodynamics/relative_symmetry.gd) cover sub-millisecond offsets and four-turn revolutions. The generic search missed one maximum and shifted the time of minimum by 50 µs in each of three close formations. The analytic calculation recovers both to within 0.1 µs. [Guard cases](../../tests/astrodynamics/relative_guards.gd) cover missing providers, cancellation, identity conflicts and flat extrema. Run `python3 tools/verify.py --phase-timeout 0 --suite relative_frames` followed by `python3 tools/check.py --phase-timeout 0 --suite SUITE` with `relative_forecast`, `relative_symmetry` and `relative_guards`.

Human review is pending for the public timing conventions, how the map presents unresolved or stationary intervals, and the optional fourth-derivative certificate. Alternatives include segment-specific derivative bounds for tabulated ephemerides and interval arithmetic with certified velocity errors for uncertain observations. Finite firing results describe the recorded Hermite interpolation. They cannot establish unrecorded motion inside a solver tick.

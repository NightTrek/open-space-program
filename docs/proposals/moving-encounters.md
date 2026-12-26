# Moving encounters for human review

**Decision pending.** This proposal exposes a navigation input for moving bodies. The existing catalogue, save format and player choices stay unchanged.

## Interface

[Encounter.scan](../../core/astrodynamics/encounter.gd) searches a parent-centred vessel conic over a closed interval. Use the same gravitational parameter `mu` that generated the conic. Times are in seconds. The offsets `first_s` and `last_s` start at the conic's system epoch `epoch_s`.

```gdscript
var result := Encounter.scan(orbit, mu, epoch_s, first_s, last_s, body, local)
var precise := Encounter.scan(orbit, mu, epoch_s, first_s, last_s, body, local, split_local)
```

The body record contains stable `source` and `destination` identifiers, a fixed `sphere_m`, parent-relative radial bounds `near_m` and `far_m`, a bound on acceleration magnitude `acceleration_mps2` and positional uncertainty `uncertainty_m`. These bounds must hold throughout the requested interval. For a Keplerian ellipse use a(1−e), a(1+e) and μ/[a(1−e)]².

The callback `local(absolute_epoch_s)` returns `position_m` and `velocity_mps` as three scalar doubles each in the vessel's parent-centred inertial axes. When supplied, `split_local(epoch_s, offset_s)` handles every sample. Preserve both time parts through phase reduction or interpolation. Adding them first can erase a sub-tick displacement.

Check `ok` and `reason` before using `event`. A successful miss has an empty event. A hit includes both IDs, `time_s` from the conic epoch, `epoch_s` and the vessel's position and velocity relative to the arriving body. A start already inside returns that start. Continue in the new frame for the remaining fraction of the tick and check for another crossing.

## Why the search works

The bound A on relative acceleration is the sum of the two acceleration bounds. A relative path deviates from its chord by at most AΔt²/8. More clearance excludes a visit. For separation d and relative velocity v, the derivative of d·v is |v|² + d·a. Bounding this derivative proves monotonicity on some intervals. Subdivide the others chronologically and refine the first inbound root. This retains brief visits between exterior samples. The tangency test includes the provider's positional uncertainty plus 32 binary64 epsilons times the outer radial bound.

## Evidence and alternatives

The [eccentric fixture](../../tests/astrodynamics/moving_encounter.gd) uses e = 0.36 and inclination 0.73 rad. At 10,782,000.123 s it compares 91 tangencies and 91 one-micrometre penetrations at different tick phases. Adding timestamps first produced 32 false visits and 19 misses. Split sampling produced zero of either, identical roots across both horizons and at most 2.25 nm radial error. The [Skein controls](../../tests/astrodynamics/navigation_edges.gd) reduced 31 false visits and 14 misses to zero, with at most 2.80 nm radial error. These are fixture measurements.

A single timestamp remains suitable where its precision suffices. A table provider could interpolate a continuous segment with certified bounds. A changing sphere requires bounds on its own motion. Before replacing circular data, route eccentric bodies around circular radius, phase and resonance shortcuts, including the live flight's inner-radius guard. This scan does not model simultaneous gravity sources or choose a departure window.

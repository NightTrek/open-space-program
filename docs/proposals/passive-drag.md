# Resolving passive aerodynamic loads

[M58-01 · #93](https://github.com/NightTrek/open-space-program/issues/93) follows the light tumbling pair in the [thermal study](https://github.com/NightTrek/open-space-program/pull/90). Base revision [9aa3feb](https://github.com/NightTrek/open-space-program/tree/9aa3feb10e1ea415ec7c9c5346fd6e2d4d065bda).

## The first bad step

Two 1 m cubes have masses 2 and 4 kg. Their centres lie 1 m apart on body Y. Start them 100 m above the surface with zero spin, no gravity, no thrust and a velocity of (1000, 0, 0) m/s relative to the gas. The 900 K parent and the 300 K child share a conducting joint. The initial air density is 1.208775 kg/m³. The same exercise with a wind of (−750, 0, 0) m/s starts at (250, 0, 0) m/s inertially.

The first failing regression was `RIGID.passive.pair.tick1.work`. The starting load was (−991195.625, 0, 0) N with a moment of (0, 0, −165199.297) N·m. The moment comes from the offset between the geometric and mass centres. Holding it for 1/120 s imparted −1376.66 N·m·s about Z. The force rotated with the body through the midpoint of that large turn. The resulting linear and angular kinetic energy more than doubled even though the work rate of the sampled load was negative.

The table uses inertial axes for each vector, gas-relative velocity for energy, and a solved age of 1/120 s. Z velocity and X and Y components of angular momentum are zero. The moving gas is a uniform translation with no planetary spin.

| Core and wind | Inertial velocity (m/s) | Angular momentum Z (N·m·s) | Energy (J) | Change (J) |
| --- | --- | ---: | ---: | ---: |
| Base, still | (538.780, 1297.101, 0) | −1376.661 | 6,324,378 | +3,324,378 |
| Base, −750 X | (−211.220, 1297.101, 0) | −1376.661 | 6,324,378 | +3,324,378 |
| Revised, still | (512.453, 94.882, 0) | −292.593 | 833,178 | −2,166,822 |
| Revised, −750 X | (−237.547, 94.882, 0) | −292.593 | 833,178 | −2,166,822 |

In still air the old X velocity exceeded 46,500 m/s by tick four. The new result was 381.5 m/s along X and −70.1 m/s along Y. Independent evidence comes from one 2 kg cube with no moment. Its side force alone reversed it to −1064.991 m/s on the base. In uniform gas the scalar equation is `dv/dt = −k v²`, with `k = ρ × 0.82 × 1 m² / (2m)`. Its positive solution at one tick is 326.265 m/s. The new result is 324.549 m/s, about 0.53% low. The production atmosphere varies with radius. The single cube drifts radially by less than 22 μm during this horizontal step.

## Choosing when to resample

Let **v** be local air-relative velocity and **ω** angular velocity relative to the gas, both in body axes. Let **F** and **τ** be the total aerodynamic force and moment about the mass centre. For mass **m** and inertia tensor **I**, define

    P = −(v · F + ω · τ)
    Q = F · F / m + τ · I⁻¹ τ

For a constant load with frozen mass, inertia and frame, expanding the two squared velocities gives

    ΔK = −hP + h²Q / 2

When P and Q are positive the held impulse adds energy above `h = 2P/Q`. Refreshing by `h ≤ P/(128Q)` limits the quadratic term to 1/256 of the sampled dissipative work. The remaining negative term is at least 255/256 of that work. This is a bound on the frozen impulse only.

[Airframe.interval](../../core/rigid/airframe.gd) also estimates the rate of turn as `S = |ω_body| + √|I⁻¹τ|` and limits the trial to `1/(32 S)`. For grazing flow, a tiny change in angle can still reverse the sign of the work. When `h S |v| |F| ≥ P`, [Craft](../../core/rigid/craft.gd) applies the aerodynamic impulse in the sampled orientation. Thrust keeps its usual midpoint orientation. Elsewhere the original combined calculation remains in place. This direction test is an estimate.

### Why a second estimate can be necessary

An inflating chute contributes drag proportional to the square of its opening fraction. A trial using the entire remaining tick can predict a large axial load. If spin then shortens the interval, the actual impulse can be almost entirely lateral. The `passive.opening.work` regression starts at (1, 1000, 0) m/s with spin (0, 0, −120) rad/s and a 0.02 m² chute. The first accepted step used to add energy. Later drag in the same tick hid that increase.

Each changed canopy is predicted without mutating the part. If the step shortens, estimate duration and direction again at the shorter age. After a repeated rejection the candidate drops by at least half. The accepted fraction is committed once. Motor, aerodynamic and contact force reporting stays in order. If no canopy changes and no member trace is requested, the solver can reuse the estimated load.

### Limits and tradeoffs

- The clock quantum, command order, propellant depletion boundary and saved representation stay the same. A single quantum may now contain many more evaluations. A support query seeds only the initial instant. Later contacts within tick zero use the contact solver's previous result.
- The frozen calculation does not establish a general inequality for the full rotating integrator, changing mass, relative planetary motion, lift and gyroscopic terms, thrust, gravity or collisions. A nonpositive sampled loss cannot supply a positive dissipation bound. A time increment must be representable when subtracted from the remaining interval. The estimator preserves progress in those cases.
- Different force sampling can change integrated heat, stress, contact and trajectories, even at the same public clock rate. Monitor these through resolved times. The last measured force is a sample at a specific instant. For a tick average, sum the accepted impulses and divide by the tick duration.
- The change introduces no cap on vehicle speed, angular rate, model dimensions or drag, and no velocity damping after the solve. Extreme loads can be expensive. The subdivision factors are numerical choices open for review.

## Repeat the measurements

Use a trusted checkout, Python 3 and Godot 4.7.2 stable. Run from the repository root. Use a fresh location for the detached base.

```sh
python3 tools/verify.py --suite passive_drag --phase-timeout 0
godot --headless --quit --script verification/passive_drag/observe.gd
tmp=$(mktemp -d)
git worktree add --detach "$tmp/base" 9aa3feb10e1ea415ec7c9c5346fd6e2d4d065bda
python3 -B verification/passive_drag/compare.py --against "$tmp/base"
```

Run the negative control separately. Expect exit code 1 with `single 120 Hz tick 1, energy 1000000 → 1134205.59 J`. Remove only the temporary clean worktree created above.

```sh
python3 -B verification/passive_drag/compare.py --control "$tmp/base"
git worktree remove "$tmp/base"
```

[observe.gd](../../verification/passive_drag/observe.gd) writes the complete velocity, angular momentum, force, moment, power, change of kinetic energy, contact count and last interval for each solved sample. [compare.py](../../verification/passive_drag/compare.py) copies each trusted core and the same measurement scripts into a temporary project with an isolated user profile. It checks one cube and both pair cases at nine rates, doubling from 120 to 30,720 Hz. Every row compares the same physical age.

| Steps per second | Single cube speed after 1/120 s (m/s) | Pair energy after 4/120 s in still air (J) |
| ---: | ---: | ---: |
| 120 | 324.548541 | 451,714.056 |
| 480 | 324.554764 | 451,793.592 |
| 1,920 | 324.581061 | 452,062.608 |
| 7,680 | 324.703189 | 453,375.295 |
| 30,720 | 325.302546 | 458,453.978 |

The public-clock rate alone does not describe the number of evaluations. At coarse rates the adaptive refresh already subdivides the tick. The single-body test also compares the uniform-density solution at 61,440 Hz.

## Nominal flight and cost

The comparison runs the base, candidate, candidate and base in that order. Each process launches Spire and Swift three times at full throttle. Each flight covers ten simulated seconds at 120 Hz. Every one-second checkpoint matched the corresponding encoded save on the base, including all repeats (120 per build).

| Vehicle | Base median wall time (range) | Candidate median wall time (range) |
| --- | ---: | ---: |
| Spire | 3.668 s (2.790–5.153) | 3.834 s (2.484–5.614) |
| Swift | 10.365 s (7.499–14.104) | 7.424 s (5.681–16.533) |

These times cover only advances. Godot user CPU time for each entire process, including startup and snapshots, was 31.173, 33.235, 28.045 and 32.566 seconds in run order on Linux with Godot 4.7.2. Other tests shared the machine. The ranges overlap heavily. Repeat on the target machine before drawing performance conclusions, especially for vehicles that subdivide frequently.

## Other checks

The [regression suite](../../tests/rigid/passive_drag.gd) covers the moving atmosphere, reversal, rotation at grazing incidence, recorded and unrecorded canopy inflation through full opening, and cutting the chute. It restores the pair through the binary64 save envelope at tick 1 plus 3/8 and compares the continued state with a single advance. It checks conducted, absorbed, radiated and latent heat and a loaded joint. A separate low pass has one touchdown and one liftoff with matching impact time and part. An intermediate implementation emitted 65 liftoffs because it treated every subdivision of tick zero as the starting pose.

The unchanged thermal study at [68e9211](https://github.com/NightTrek/open-space-program/tree/68e92119370c951ee6eaf327ac3bcf27dc67b212/verification/thermal_balance) can run with this core in a disposable copy. Its 4,941 wall-pair observations include staging and restart at tick 73 plus 3/8. Maximum balance error was 2.052 × 10⁻⁹ J in the controlled cases. Crossflow peaked at 1000 m/s at tick zero.

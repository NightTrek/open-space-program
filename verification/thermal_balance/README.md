# Heat across a single joint

The [#71](https://github.com/NightTrek/open-space-program/issues/71)
comparison passes with the [passive aerodynamic load update](../../docs/proposals/passive-drag.md)
from [#153](https://github.com/NightTrek/open-space-program/pull/153).
On the integrated core at `5c3eb9a`, all 4,941 controlled pairs and 13
broadside pairs passed at the original tolerances. The broadside speed
peaked at the initial 1,000 m/s and fell to 521.235 m/s at tick 1.
The largest broadside energy residual was 2.1419e−10 J. These are
observations of this fixture. The [first discrepancy](#first-discrepancy)
below records the earlier behavior for comparison.

From the repository root, use Python 3.10+ and Godot 4.7.2 stable. Set
`GODOT` to a trusted editor executable if it is outside PATH.

```sh
python3 -B verification/thermal_balance/test_balance.py
python3 -B verification/thermal_balance/check.py
python3 -B verification/thermal_balance/check.py --crossflow
python3 -B verification/thermal_balance/check.py --mutant
python3 -B verification/run.py --only thermal_balance
```

The five Python tests exercise the independent reference, energy signs and
rejection of invalid readings. The default command runs every production
case. The third command isolates the broadside comparison. Both production
commands should exit 0. The fourth command deliberately omits one transfer
in a temporary copy and should exit 1. The final command runs both the
complete comparison and its failure control, checking the engine banner,
observations and exact first failure. This replay is also in `--all`.

## Reference and sign

Two one-metre cubes touch along craft Y. The centres are one metre apart
and the joint radius is 0.5 m. Geometry and properties are synthetic. The
[observer](observe.gd) supplies them to the production
[rigid craft](../../core/rigid/craft.gd). It reads the resulting wall
telemetry through `Craft.inspect`.

| Part | Mass | Specific heat | Capacity | Conductivity | Initial temperature |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1, parent | 2 kg | 100 J/(kg K) | 200 J/K | 120 W/(m K) | 900 K |
| 2, collar | 4 kg | 150 J/(kg K) | 600 J/K | 240 W/(m K) | 300 K |

Assume constant capacities, uniform temperature within each part, a single
conductive path, no mass change and no external heat. Initial sensible energy
is 360,000 J relative to zero kelvin. The equilibrium temperature is
`(C1 T1 + C2 T2) / (C1 + C2)`, or 450 K. Reversing the initial temperatures
gives 750 K. A positive signed transfer means heat entered that part.

The two half-metre paths act in series. The resistance is
`R = (0.5 / 120 + 0.5 / 240) / (π / 4)` K/W. Thus the conductance is
40π W/K. Subtracting the two energy equations gives exponential decay of
`D = T1 − T2` with time constant `τ = R C1 C2 / (C1 + C2)`. The
[Python reference](balance.py) evaluates `D(0) exp(−t / τ)` over the entire
elapsed time using 48 decimal digits. The two temperatures follow from D
and the conserved weighted mean. Each expected transfer is `Cᵢ ΔTᵢ`.

## Comparisons

- **Insulated pair.** Zero gravity, gas density, emissivity and phase capacity.
  Every solved tick at 120 Hz through tick 2,400 is compared in both directions.
  The parent lost 626.130380314 J on the first tick and gained the same amount
  when reversed. After 20 s the first pair reached 450.000023798 K and
  449.999992067 K. A 450 K pair also ran 120 ticks with zero transfer.
- **Stage and resume.** At tick 73 another 3/8 tick is pending. A fresh
  craft restores the in-memory checkpoint and advances in one call. Its full
  analysis must match the uninterrupted run exactly. A second restored craft
  calls `stage()` with a 2 N s release. The released collar and parent retain
  their own records. No counter or temperature changes at release, one tick
  later or at tick 2,400 on the disconnected bodies.
- **Incoming heat, radiation and phase storage.** Both walls have emissivity
  0.25. Part 1 has 1,000 J of phase storage above 650 K. The axial case checks
  constant speed of 1,000 m/s and zero spin through 12 ticks in air.
  Part 2 absorbs heat, both radiate and part 1 fills the phase reservoir.
  The per-part residual is `C ΔT − conducted − absorbed + radiated + phase`
  in joules. This check uses observed external terms. It makes no prediction
  of the airflow, radiation law or ablation rate.

At [9f8f1e64](https://github.com/NightTrek/open-space-program/tree/9f8f1e6410b0fd7a1b753a4c8a1bfad2bdb1c771)
these cases covered 4,941 wall pairs. Maximum errors were 2.0518e−9 J in
balance, 2.6148e−12 K in insulated temperatures and 7.276e−10 J in transfer.
Both conduction counters must cancel exactly. The comparison allows 16
binary64 spacings at 900 K and 32 at 600,000 J per elapsed tick, counting
at least one tick. Those are numerical checks for this experiment, based on
the largest insulated starting temperature and energy. They give no general
roundoff guarantee.

## First discrepancy

The observations in this section use the earlier rigid-body core, before
the aerodynamic update. Replaying the same broadside comparison with
`core/` from `68e92119` still reproduces all five failing ticks.

### Mechanical growth at tick 1

The broadside fixture starts at 100 m altitude, moving at 1,000 m/s along
+X without spin, wind, gravity or thrust. At 120 Hz, speed rose to 1,404.55,
3,620.04 and 9,609.73 m/s on the first three ticks with zero contacts.
The first contact and the 46,507.3 m/s reading both occurred on tick 4.

The initial [density](../../core/flight/vehicle.gd) is
`1.225 exp(−100 / 7500) = 1.208775073 kg/m³`. Zero axial drag still leaves
[side loading](../../core/rigid/airframe.gd) on two 1 m² faces with a
coefficient of 0.82. Each sees about 495,598 N against the flow. The centre
of mass is 2/3 m above part 1, so the two forces also produce a net torque.
Using the initial force and torque readouts reproduces the first step of
[`Craft._step`](../../core/rigid/craft.gd) and [`Frame.turn`](../../core/rigid/frame.gd).

| Quantity | First step with Δt = 1/120 s |
| --- | --- |
| Mass and inertia about Z | 6 kg and 7/3 kg m² |
| Force along X and torque about Z | −991,195.625 N and −165,199.296875 N m |
| Final spin, `ω = torque × Δt / I` | −589.997489 rad/s |
| Midpoint angle from rest, `θ = ω Δt / 4` | −1.22916144 rad |
| Body-frame increment, `u = force × Δt / mass` | −1,376.66059 m/s |
| Inertial velocity, `(1000 + u cos θ, u sin θ, 0)` | (538.7802, 1,297.1009, 0) m/s |

Translational plus rotational kinetic energy rose from 3.000 to 6.324 MJ.
The initial momentum divided by the drag magnitude gives a 6.053 ms
timescale. The solver samples force once and rotates the impulse through
the midpoint attitude over an 8.333 ms tick. The step size relative to this
rapid change in flow and orientation is a likely source of the growth.

### Heat accounting at tick 6

By tick 6 the parent had absorbed and radiated about 307 MJ each.
The spacing of consecutive binary64 values at that scale is 5.9605e−8 J.
The original budget is smaller. Summing the reported channels with
`math.fsum` cannot recover precision already lost in those counters.

```text
crossflow tick 6 part 1 energy balance 3.43679857906e-08 J exceeds 2.235e-08 J
```

Five ticks failed. The default run retains this case and its original
threshold. The residual alone cannot establish that the internal joint
created energy.

### Reproduce the separate mechanical observations

To reproduce the earlier failure without changing the working tree, copy
`verification/thermal_balance/` into the same relative location under a
temporary root. Extract `git archive 68e92119 core` there and run the copied
`check.py --crossflow`. With the updated core this command instead passes.

The following observations came from a disposable diagnostic using Godot
4.7.2. To repeat it, copy the earlier `core/` and [observe.gd](observe.gd)
to a temporary project with `config_version=5` in `project.godot`. In that
copy, replace the two `_record` calls inside `_run` with prints of
`body.state.speed_mps`, `velocity_mps`, `angular_rps` and `contact_count`.
Read `aero_body_n` and `torque_nm` at tick zero. Run
`godot --headless --quit -s observe.gd -- --crossflow` from the copy.

1. Repeat with `setup.analysis` true and false before `configure`. Both
   runs gave identical speeds and spins through tick 6. After tick 1, restore
   `body.snapshot()` into a fresh `Craft.new(Fixture)`. Advance both bodies
   to ticks 2 through 6. Their snapshots matched exactly at each tick.
2. Separately restore the initial snapshot and call `stage()` before stepping.
   The release left both X velocities at 1,000 m/s. At tick 1 they were
   −1,065.17 m/s for the 2 kg parent and −32.45 m/s for the 4 kg collar.
   The light parent also overshot in air. The staged heat check above uses
   vacuum and the original broadside run has no staging event.
3. With analysis enabled, set `setup.hz` to each rate below and replace
   the crossflow case's 12 ticks with `6 × hz / 120` ticks. Read speed at
   tick `4 × hz / 120` to compare at the same physical time.

| Solver rate (Hz) | 120 | 240 | 480 | 960 | 1,920 | 3,840 | 7,680 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Speed at 1/30 s (m/s) | 46,507.28 | 206.26 | 286.34 | 349.95 | 372.49 | 382.52 | 387.30 |

Only the 120 Hz trial had contact by that time. A follow-up could compare
kinetic energy before contact and speed at common times under further tick
refinement. These observations establish no acceptance thresholds or
preferred solver rate.

## Deliberately missing transfer

`--mutant` removes the parent temperature update in
[Thermal._conduct](../../core/rigid/thermal.gd) in the disposable project.
Both signed counters still agree. Part 1 fails the independent energy check
at hot tick 1 with a **+626.949982233 J** residual and exit 1. The incorrect
temperature changes the second half-step, so the residual differs from the
healthy one-tick transfer. An unrelated error or surviving mutant exits 2.

This experiment leaves multi-joint networks, variable capacities, long
passive coasts, physical erosion, mechanical energy and file durability
outside its claims. The production model records phase energy without
removing mechanical mass. No gameplay or CI rules change.

Original AI-assisted verification work for M57-07 under the
[repository license](../../LICENSE). No external assets or player data.

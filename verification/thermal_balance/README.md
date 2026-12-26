# Heat across a single joint

**Draft for [#71](https://github.com/NightTrek/open-space-program/issues/71).**
The insulated pair, staged split, resumed flight and axial heating case agree
with their checks. The default comparison still exits 1 on a broadside
flight. See [the first discrepancy](#first-discrepancy) below.

From the repository root, use Python 3.10+ and Godot 4.7.2 stable. Set
`GODOT` to a trusted editor executable if it is outside PATH.

```sh
python3 -B verification/thermal_balance/test_balance.py
python3 -B verification/thermal_balance/check.py
python3 -B verification/thermal_balance/check.py --crossflow
python3 -B verification/thermal_balance/check.py --mutant
```

The five Python tests exercise the independent reference, energy signs and
rejection of invalid readings. The default command runs every production
case. The third command isolates the unresolved broadside failure. The last
one deliberately omits one transfer in a temporary copy. Check the first
failing part and tick to distinguish those results.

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

The original mixed fixture entered air along X at 1,000 m/s. Setting the
axial drag coefficient to zero still leaves
[side loading](../../core/rigid/airframe.gd). Speed reached 46,507.3 m/s
at tick 4. By tick 6 the parent had absorbed and radiated about 307 MJ each.
The spacing of consecutive binary64 values at that scale is 5.9605e−8 J.
The original budget is smaller. Summing the reported channels with
`math.fsum` cannot recover precision already lost in those counters.

```text
crossflow tick 6 part 1 energy balance 3.43679857906e-08 J exceeds 2.235e-08 J
```

Five ticks failed. The default run retains this case and its original
threshold. The large speed change needs separate examination. The residual
alone cannot establish that the internal joint created energy.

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

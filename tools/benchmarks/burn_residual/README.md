# Commanded burns and measured velocity

[M57-04](https://github.com/NightTrek/open-space-program/issues/68) compares Pearl's instantaneous plan, finite [rehearsal](../../../core/maneuvers/rehearsal.gd), executed burn and unpowered coast. The [base revision](https://github.com/NightTrek/open-space-program/tree/9aa3feb10e1ea415ec7c9c5346fd6e2d4d065bda) supplies the planner, actuators and vehicle.

## Reproduce

Use Python 3.10+ and the standard Godot 4.7.2 stable editor from a trusted checkout. Set `GODOT` or pass `--godot EXECUTABLE` if needed. Each invocation runs one headless process on a temporary copy of the core and the [Pearl fixture](../../../tests/maneuvers.gd) with a disposable profile. No downloads or player saves are needed.

```sh
python3 -B tools/benchmarks/burn_residual/run.py
python3 -B tools/benchmarks/burn_residual/run.py --json
python3 -B tools/benchmarks/burn_residual/run.py --reverse-sign
```

The first command prints a summary. The second includes full observations and signed residuals. The last deliberately reverses the expected tangential sign in the independent comparison while flying the same positive command. Its first failure on the base revision was exit 1 with

```text
FAIL prograde.tick[3600].target.forward_mps expected -12, observed 12.0
```

## Setup and measurements

[observe.gd](observe.gd) saves Pearl once with the Wren staged at zero throttle. A 1% Flask fill gives 18 kg of propellant and 1,141 kg total mass. Every trial restores two copies of this same wire-encoded orbit, one for the [burn queue](../../../core/maneuvers/queue.gd) and one for the coast. The quick estimate and finite rehearsal run before arming and must leave the live state and draft intact.

- Use Vela-centred inertial SI coordinates. The craft starts at (0, 1800000, 0) m moving toward −Z. At T = 30 s, tick 3600 at 120 Hz, resolve the order in F/R/N axes. R is outward along position, N is along position crossed with velocity and F is N crossed with R. Hold that target inertially. Positive normal initially points toward −X.
- Compare at t = 0, at the node, 1, 15, 30, 60, 120 and 240 ticks later, at forecast closure and at 40 s. Both clocks must hit each integer tick with zero pending fraction. Each row contains position, velocity, mass, stocks, cumulative fuel and impulse. The engine quantity `delta_mps` is the integrated thrust contribution using changing mass and attitude. `spent_mps` accumulates magnitudes. `impulse_ns` is gross scalar impulse J in N·s.
- `net_mps` = v_burn(t) − v_burn(T). `matched_mps` subtracts v_coast(t) − v_coast(T) from this vector. Subtracting two changes removes the small pre-node propagation difference. `matched_minus_engine_mps` can still include different gravity along the two paths, rotating mass-centre transport and integration error. The summary uses magnitudes of vector changes. A speed difference alone loses direction.
- The prograde case restores a fresh craft and queue at tick 3630 under power. Compare both snapshots exactly then and at each later sample. The interrupted case instead cancels at that tick and checks that throttle and thrust stay at zero with no further fuel debit. The finite forecast assumes no future manual intervention. All four uninterrupted cases require exact agreement with the rehearsal's final position, velocity, receipt, fuel and impulse.
- The receipt closes on a controller boundary. At that exact tick a sample taken before the next update can still say Firing. In the shortfall trial the engine depletes its tank at 31.874606 s within a physics tick. The controller records No usable thrust at 31.9 s.

## Sample results

Using Godot 4.7.2 on the base revision, the velocity columns below are magnitudes in m/s from the node to receipt close. The final gap is the distance in metres between the live vehicle and the impulsive estimate at 40 s.

| Request F/R/N (m/s) | Close (s) | Fuel used (kg) | J (N·s) | Engine | Net | Matched | Remaining | Final gap (m) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 12/0/0 | 30.5833 | 3.7451 | 13669.52 | 12.000 | 12.752 | 12.000 | 0.000 | 3.838 |
| 0/12/0 | 30.5833 | 3.7451 | 13669.52 | 12.000 | 7.679 | 12.000 | 0.000 | 3.840 |
| 9.6/0/7.2 | 30.5833 | 3.7451 | 13669.52 | 12.000 | 12.752 | 12.000 | 0.000 | 3.838 |
| 12/0/0 interrupted | 30.2500 | 1.1857 | 4327.82 | 3.795 | 4.222 | 3.795 | 8.205 | 82.644 |
| 120/0/0 fuel limited | 31.9000 | 18.0000 | 65700.00 | 58.040 | 59.696 | 58.040 | 61.960 | 678.951 |

Gravity opposes the outward command. The matched coast removes most of that contribution. A forward 12 m/s burn leaves only about 0.0000022 m/s between the matched and engine vectors at closure, yet the craft is separated from the instantaneous plan by about 3.84 m at 40 s. Delivering the velocity over time means the craft travels less distance while thrust builds.

## Independent limits

[run.py](run.py) checks the unpowered circular solution at every sample. For radius r and μ = 2.4 × 10¹³ m³/s², set v = √(μ/r) and θ = vt/r. Position is r(0, cos θ, −sin θ) and velocity is v(0, −sin θ, −cos θ). The direction and circular comparisons allow 64 binary64 spacings at the respective vector scale for arithmetic order and trigonometric rounding.

For one vacuum Wren with exhaust speed u = 3650 m/s, the ideal straight-line change for fuel debit q is −u ln(1 − q/m₀). The prograde example gives 12.0000 m/s, while holding mass fixed would give J/m₀ = 11.9803 m/s. Using the entire 18 kg gives 58.0401 m/s, explaining the shortfall on a 120 m/s command. The estimate's ideal fuel cost is m₀(1 − exp(−|command|/u)). The stock, mass, receipt, engine meter, J/u and ideal cost checks use the existing maneuver fixture's 10⁻⁹ kg ledger precision. Completion uses the pilot's own accuracy. The observed trajectory gaps are descriptive and impose no new flight limits.

Check the meters at every sample. Take q from the change in remaining tank stock. The empty tank reads exactly 0 kg at tick 3828 in the shortfall trial, while summing the many small engine debits gives 18.00000000000001 kg. Compare the independent running totals at the same 10⁻⁹ kg ledger precision. Multiplying that precision by the derivative u/(m₀ − q) gives the allowance for the integrated scalar speed change in m/s. Turning can reduce the magnitude of the vector sum below that total.

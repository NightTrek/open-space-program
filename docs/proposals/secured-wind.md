# Wind on a secured vehicle

**Pending human review.** This change records the force and heat a stationary restraint must withstand. It adds no strength rating, wind limit, automatic release or damage rule. The pilot still chooses when to secure a vehicle and when to leave.

## A reproducible discrepancy

Place the [reference panel](../../tests/rigid.gd) on the pad, enable analysis and set inertial wind to `[0, -50, 0]` m/s. The 100 kg box has its centre 0.5 m above sea level, a 2 m² front face, drag coefficient 0.5 and working nose radius 0.5 m. The free resting box and the secured one see the same 50 m/s of relative flow. At the first 120 Hz tick both report 1,531.15 Pa of dynamic pressure.

| Measurement | Free contact | Previous restraint | Corrected restraint |
| --- | ---: | ---: | ---: |
| Compressive support, N | 2,468.65 | 937.50 | 2,468.65 |
| Surface heating, W/m² | 35.804 | 0 | 35.804 |
| Wind energy received, J | 0.59673 | 0 | 0.59673 |

The old restraint calculated weight and centripetal acceleration on engagement. Every subsequent analytical step bypassed wind heating, even in moving air. The two missing terms were the actual aerodynamic force and convection at the exposed wall.

## What the restraint measures

Call `craft.support_reaction()` after a command or advance. A free vehicle returns an empty dictionary. A held one returns detached measurements in the current body's inertial frame. The axes follow the [rigid flight model](rigid.md).

| Field | Physical meaning |
| --- | --- |
| `force_n` | Three components of force applied by all restraints together, in newtons |
| `normal_n` | Signed outward component in newtons. Positive means compression and negative means tension in the tie-downs |
| `lateral_n` | Three components in the tangent plane, in newtons |

A secured centre co-rotates with the ground. Its velocity is **v = Ω × r**. For outward unit vector **u**, mass **m** and gravity parameter **μ**, the restraint supplies **m(Ω × v + μu / |r|²) − Fₐᵢᵣ**. The aerodynamic term comes from the same body-axis forces used in free flight, rotated into the inertial frame. This includes lift and side loads from the installed control surfaces. The aggregate reaction does not resolve attachment loads, restraining moments or local stress.

The existing `ground_n` field reports the compressive component. A strong upward wind can make that value zero while the normal force is negative. Commands, clock advances and restoration refresh the measured support from the current pose, including when thermal analysis is off. Neither that readout nor the wall solver moves the vehicle. Capture impulses and contact speed retain their original meaning.

## Heat during a long hold

The solver uses the [existing diagnostic wall assumptions](rigid.md#optional-structural-and-thermal-measurements). They include the illustrative Sutton–Graves coefficient 1.83 × 10⁻⁴ in SI, air heat capacity 1,005 J/(kg K), initial temperature 288 K, the part's thermal properties and its projected exposure. This comparison checks consistency with the flight model. A cold-wall stagnation correlation does not establish real low-speed heat transfer for a parked aircraft.

1. The first held tick uses the same wall calculation as active flight, with no relative spin between deck and gas. Velocity relative to the air is the negative of the inertial wind.
2. During the remaining interval the wall absorbs up to **P = A 1.83 × 10⁻⁴ √(ρ / rₙ) V³** watts. At or below 288 K the full input applies. It decreases linearly to zero at **288 + V² / (2 × 1,005)** K. Radiation transfers **εσ Aₛ (T⁴ − B⁴)** watts to a bath at **B** kelvin. The limiting equilibrium balances these two terms.
3. [HeldWall](../../core/rigid/held_wall.gd) solves for that equilibrium. Each linear heating branch uses exponential relaxation and its time integral for the energy meters. Radiation uses secants with temperature spacing at most 1/512 of the higher endpoint or bath scale. The solver refines in temperature space. Advancing a century costs no loop over ticks.
4. The present environment has a steady inertial wind. A rotating restraint changes which surfaces face it. [Thermal](../../core/rigid/thermal.gd) estimates mean projected area using two-point Gaussian quadrature over angular intervals no larger than an octant. A single revolution represents all whole turns. A partial turn gets its own weight. The final exposure determines whether the endpoint reports incident flux.

Whole-interval exposure can smooth transient shadows, and linked nodes still exchange heat in two half-steps. Shield phase storage uses the same finite energy account as active flight. Temperature and flux peaks on a long hold represent sampled endpoints. There is no fabricated per-second history. A future changing weather field would need to divide the retained interval at actual environmental changes.

## Checkpoints

The existing `vela-rigid/1` record keeps the mechanical anchor. When analysis runs in nonzero wind and actual gas, `analysis.passive.wind` is the optional boolean `true`. Its retained tick and starting wall values let any later display interval reproduce a single advance. A save needs an active restraint, moving gas, enabled recording and a nonempty interval beginning at or after capture for that marker to be valid. Release clears the wind interval. Suspending or restarting analysis also resets its integration epoch.

Older holds have no marker. Preserve their recorded temperatures, phase changes and joules. Recompute current mechanical support on restore and start wind heating at the next advance from the load instant. Earlier time gains no retroactive heat. Calm and airless records retain the original shape and calculation.

## Evidence and limits

Run the [focused suite](../../tests/rigid/anchored_air.gd) and the existing flight regression with Godot 4.7.2.

```sh
python3 tools/check.py --suite anchored_air --phase-timeout 0
python3 tools/check.py --suite rigid --phase-timeout 0
```

The regression also holds the catalog Swift in a fractional crosswind, commands flaps, measures all force components, advances a day and releases on staging. It checks automatic capture after impact, signed tension, a rotating panel, an exact mid-tick checkpoint through the numeric archive, a 300-day partition and a century of insulated heating. For a single wall in a constant-input branch, the independent reference integrates **C dT/dt = k(E⁴ − T⁴)**. With **x = T / E**, the primitive is **¼ ln((1+x)/|1−x|) + ½ atan(x)**. The 1,000 K initial wall reaches 474.0924 K in one hour, compared with 474.0940 K from that integral.

An independent fourth-order time integration checked 360 single-panel temperatures across wind speeds from 0.02 to 300 m/s, starts from 0 to 1,000 K and intervals from 0.25 s to 100 years. The maximum difference was below 0.0032 K. A separate comparison with the unmodified solver at `cc7fd10` produced 48 identical full-precision checkpoint strings across calm, rotating calm, windy vacuum and weightless vacuum, with analysis on and off.

On a shared Linux software testing host, 200 consecutive one-panel advances per case took about 0.61 ms each for a 300-day hold with recording and 0.54 ms each for 100 years. With a rotating surface they took 1.27 and 1.43 ms respectively. These measurements include full vehicle readout refresh and vary with other workloads. They establish no performance threshold.

# M57-05 · Where the wheel impulse goes

A Bobbinet starts 0.11328125 N m s below its 48 N m s storage limit. Full negative pitch requests −14.5 N m. Over 1/64 s the body can take only −0.11328125 N m s, half the requested impulse. The rotor gains the same amount. Reversing pitch then delivers the full positive impulse. This distinction matters when reading a saturated craft's instruments.

[Issue #69](https://github.com/NightTrek/open-space-program/issues/69) · [Game revision 9aa3feb](https://github.com/NightTrek/open-space-program/tree/9aa3feb10e1ea415ec7c9c5346fd6e2d4d065bda) · [Numerical bounds](bounds.md)

## Reproduce

From the repository root, use Python 3.10+ and the standard Godot 4.7.2 editor. Set `GODOT` to override `godot`. The experiment runs headlessly against a temporary copy of the core and uses no player files or random seed.

```sh
python3 tools/verify.py --suite attitude --phase-timeout 0
python3 -B verification/wheels/check.py
python3 tools/check.py --suite rigid --phase-timeout 0
```

Run either negative control separately. Each must exit 1 on its specific observation. An engine or setup error is a different failure.

```sh
python3 -B verification/wheels/check.py --mutant reaction
python3 -B verification/wheels/check.py --mutant drive
```

* **First failure** at tick 1, 1/64 s. Swapping the rotor endpoints passed to the body reverses the reaction. The wheel reaches 48, but `free.tick1.balance_nms` sees total inertial x momentum of 48.11328125 instead of 47.88671875. The error is 0.2265625 N m s against a derived 1.91545 × 10⁻¹³ N m s bound.
* Reversing the drive sign instead fails `free.tick1.rotor_nms`. The rotor reads 47.66015625 instead of 48. Conservation alone permits this wrong turn.

## Model and correspondence

In [the drive](../../core/rigid/wheels.gd), each enabled rotor stores a **body-frame vector** h. With damping off, [the stick](../../core/rigid/airframe.gd) is (pitch, roll, −yaw), limited to unit length. Multiply by the rated torque to get u in N m. For duration d in seconds, project h − du onto the ball of radius C. Interior points stay put. Outside, the closest point has length C and lies on the same ray, by the dot product bound. The wheel's body-frame reaction impulse is h₀ − h₁. A zero-duration read projects out only the outward component of the rotor demand at capacity and changes no state.

Let R map body axes to inertial axes, I be the inertia tensor about the craft centre and ω the body rate in rad/s. For a closed rigid assembly with fixed I, define b = Iω + Σ h. Internal torques cancel in the sum. Its inertial derivative is R(db/dt + ω × b), equal to the external torque. Integrating that torque gives the angular impulse J. The spin balance in N m s is

```text
L₀ = R₀ (I ω₀ + Σ h₀)
I ω₁ = R₁ᵀ (L₀ + J) − Σ h₁
L₁ = R₁ (I ω₁ + Σ h₁) = L₀ + J
```

The last equality uses orthogonality. It holds for any endpoint orientation, so the balance cannot certify the attitude integrator. [Craft](../../core/rigid/craft.gd) passes actual rotor endpoints to [Frame.turn](../../core/rigid/frame.gd). The checker independently reconstructs L with a normalized rotation matrix and exact rational arithmetic on the recorded binary64 components. It never treats the displayed instantaneous torque as the step impulse.

## Live craft measurements

[The observer](observe.gd) uses stock parts and validated rigid snapshots for the initial charge and steady jet spool. All trials use zero gravity, zero gas density and pressure, no surface, no damping or restraints, and diagonal tensors. The 40 measured steps each include a zero-duration read and a binary snapshot restored into another craft. Both states must agree before and after that tick. Three extra reads probe transverse torque at capacity and the disabled case. This exercises in-memory reload, excluding disk durability.

| Tick at 64 Hz | Pitch | Rotor x, N m s | Wheel reaction on body, N m s | External J with jets, N m s |
| --- | ---: | ---: | ---: | ---: |
| 1 | −1 | 48 | −0.11328125 | +2.96875 |
| 2 | +1 | 47.7734375 | +0.2265625 | +2.96875 |
| 3 | 0 | 47.7734375 | 0 | +2.96875 |

* The free craft's largest balance error was 1.67 × 10⁻¹⁷ N m s. With the wheel disabled from rest, demand on all three axes produced zero wheel torque, storage and body motion. A disabled rotor carrying a prior charge is outside this trial.
* **External couple.** Two steady Darter jets push in opposite y directions at z = ∓1 m. Each contributes +95 N m about x. The craft turns only about x, so the impulse stays along inertial x. Mirrored Droplet 65 tanks keep the centre fixed. On the solver's common tensor Ī = (I₀ + I₁)/2 the largest error was 3.46 × 10⁻¹⁵ N m s. With each endpoint's own tensor, ΔL − J was −5.65 × 10⁻⁶, −1.76 × 10⁻⁵ and −2.98 × 10⁻⁵ N m s along x. Substitution gives the additional term (I₁ − I₀)(ω₁ + ω₀)/2 in this principal-axis case. Fuel leaves the vehicle.
* An earlier single tank displaced by 1 m failed `jets.tick1.no_translation` at +3.49 × 10⁻⁸ m/s along z. A turning craft transports its shifting centre as that tank drains. The mirrored fixture retains the exact zero-translation check.
* **Oblique saturation.** With pitch, roll and yaw (−0.75, 0.5, 0.25), the rotor reached (47.9998333, −0.1131473, 0.0565737) N m s. The error in inertial balance was 2.57 × 10⁻¹⁴ N m s.
* **Release.** Two loaded Bobbinets separate at a Fallow 160. Its opposite 360 N s impulses act at one point and cancel about the original centre. Each body's intrinsic spin needs the orbital term (pᵢ − p₀) × mᵢ(vᵢ − v₀) in that frame. The largest component error was 4.34 × 10⁻¹⁵ N m s. Opposite subsequent commands act on distinct restored rotors.

## Attitude sensitivity

The final run begins with a cyclic permutation of the body axes and rates (0.25, −0.5, 0.125) rad/s. Hold pitch, roll and yaw (−1, 1, 0.5) for 1/16 s. The normalized stick passes through binary32. The rotor stays below capacity.

| Hz | Largest one-tick component error, N m s | Sum of absolute endpoint drift components, N m s | Angle to previous resolution |
| ---: | ---: | ---: | ---: |
| 64 | 1.32 × 10⁻¹⁴ | 7.44 × 10⁻¹⁴ | — |
| 128 | 1.31 × 10⁻¹⁴ | 1.61 × 10⁻¹³ | 9.50 × 10⁻⁷ rad |
| 256 | 8.84 × 10⁻¹⁵ | 8.70 × 10⁻¹⁴ | 2.37 × 10⁻⁷ rad |

The angular gap fell roughly fourfold. These Linux x86-64 observations with Godot 4.7.2 and Python 3.12.14 establish neither a general convergence rate nor a maximum drift. The unchanged attitude suite passed 177 checks before and after the experiment. The rigid suite passed 238. No gameplay limit, tick-rate change or release gate is proposed. Full headless and rendered integration remain separate checks.

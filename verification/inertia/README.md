# Inertia from the bench through separation

[M57-01](https://github.com/NightTrek/open-space-program/issues/65) compares the mass, fuel, centre and six independent inertia components reported by the [design bench](../../core/drafting/review.gd) and [flight body](../../core/rigid/body.gd) against a separate calculation. The example uses the [game core at 9aa3feb](https://github.com/NightTrek/open-space-program/tree/9aa3feb10e1ea415ec7c9c5346fd6e2d4d065bda/core).

## Run offline

From a trusted checkout with Python 3.10+ and the standard Godot 4.7.2 stable editor, run these commands separately. Use `GODOT` or `--godot EXECUTABLE` to select the editor.

```sh
python3 -B verification/inertia/check.py --drop-axis
python3 -B verification/inertia/check.py
```

The first command intentionally exits 1. It omits the Drum's contribution `m(dy² + dz²)` to Ixx in the reference. The first mismatch on the base revision was

```text
FAIL asymmetric.bench.Ixx expected 64669.15388824562, observed 121693.47768587468, tolerance 1.86e-09
```

The second command checks all 25 readings. Both use a temporary copy of the core, a disposable profile and one headless process. An observation error or mismatch exits nonzero. This is an optional check with no gameplay limits or extra dependencies.

## Worked example

[observe.gd](observe.gd) loads two tilted tanks via the blueprint reader and launches the same blueprint through `Runway.launch`. The poses define a numerical fixture, independent of whether an unpowered pair could take off. The [craft frame](../../docs/proposals/rigid.md#reference-frames-and-measurements) has +X starboard, +Y noseward and +Z dorsal. Positions are part origins relative to the construction origin. Each inertia tensor is about the **current mass centre in craft axes**. World position and attitude never enter the sum.

| Part | Origin (m) | Basis.from_euler (rad) | Dry + current fuel (kg) |
| --- | --- | --- | --- |
| Drum | (−0.75, 2.25, 1.5) | (0.38, −0.26, 0.51) | 520 + ¼ × 5700 |
| Cask | (1.25, −3.25, −1) | (−0.47, 0.43, −0.31) | 1800 + ¾ × 20000 |

Together they weigh 18,745 kg. The launch centre is approximately (1.042478, −2.679314, −0.740597) m. The symmetric tensor in kg·m² has entries (xx, yy, zz, xy, xz, yz) ≈ (121693.478, 50753.267, 109300.721, 17145.064, 10652.900, −9039.971).

[check.py](check.py) uses catalogue dimensions, dry masses, fills and poses, independently of the catalogue's precomputed moments and the [production sums](../../core/rigid/inertia.gd). For these cylindrical envelopes, shell and contents share a uniform spatial distribution. The transverse variance of a disk of radius r is a = r²/4 on either diameter. The axial variance along length L is b = L²/12. With u the local +Y unit vector rotated into craft axes, E the identity and ᵀ transpose, compute

```text
m = dry + remaining fuel
c = Σ(m p) / Σm                  d = p − c
S = Σ m [a E + (b − a) u uᵀ + d dᵀ]
I = trace(S) E − S
```

This explains the negative signs of the off-diagonal second moments. The code sums the other two diagonal entries directly to avoid subtractive cancellation.

## Independent checks and precision

- Turn only the Cask, then check separate variants with a rigid (8, −4, 2) m translation and a YZ reflection. Translation moves the centre and preserves inertia. Reflection changes the signs of centre X, Ixy and Ixz. Two equal mirrored Drums cancel both X products exactly. Empty and full pairs exercise both fill endpoints.
- Launch stock Spire, ignite and burn at full throttle for 120 ticks at 120 Hz. Check Cask depletion, then fire stage 1 at that same tick. Check IDs 1–4 and 5–7 separately with their own centres and unchanged stocks. Encode the range with the real JSON wire format, restore into a fresh range, advance both to tick 180 and check Drum consumption. Require exact agreement of the recorded mass data before and after resuming. Live tank readings are inputs here. This experiment does not verify the fuel flow law.
- Godot stores blueprint poses and dimensions as single-precision vectors. The reference reconstructs u from the blueprint's (x, y, z, w) quaternion and checks it against the original basis within eight binary32 epsilons for conversion and normalization. It rounds the expected bench centre to a standard Vector3. Flight centres and both tensors use binary64.
- Python uses `math.fsum`. Different rotation formulas, operation order, reciprocal multiplication and sequential additions in the game can round differently. For these two-to-seven-part sums, the check allows 64 binary64 spacings at the input scale (mass, coordinate magnitude, unit direction or tensor trace). Scaling before cancellation keeps near-zero products meaningful. This is a regression comparison for these fixtures, with no claim of a general floating-point error bound.

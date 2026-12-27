# Propellant accounting across depletion and staging

M49-03 is an optional verification experiment. Its physical claim is that an interval transfers mass out of the eligible tanks into the burn meter, and separation preserves the combined inventory and consumed mass. A tank's history follows its own part ID even when it supplied an engine on the other side of a release collar.

## Reproduce from the repository root

```sh
python3 -B verification/propellant/check.py
python3 -B verification/propellant/check.py --mutant
python3 -B verification/propellant/prove.py
```

The first command needs Python 3.10+ and the usual Godot 4.7.2 stable editor. Set `GODOT` or use `--godot EXECUTABLE` to select the editor. It copies the current core scripts, the observer and generated inputs to a temporary project with its own profile. The reference answers stay in Python. Use a trusted checkout and engine.

The **second command should exit 1**. It replaces the sole `out.used += spent` in the temporary copy of [Feed.draw](../../core/propellants/feed.gd) with `out.used = spent`. At full command, 20 kg/s of ethanol and 30 kg/s of oxygen both run dry at 1/64 s. The last line overwrites the first. The reproducible first failure is

```text
FAIL tie.used_kg: expected 0.78125 kg, observed 0.46875 kg, error 0.3125 kg > 7.11e-15 kg
```

A missing tool, script error or other failure does not demonstrate detection. Nothing in the checkout is mutated.

The **third command is separate**. It uses a locally installed Z3 executable or the Z3 C API through Python's standard `ctypes`. Choose a trusted installation with `--z3 EXECUTABLE` or `--library LIBZ3`. It prints the solver version and checks the full ordered response. A missing solver, missing result, unsatisfiable assumptions, unknown result or unexpected counterexample fails this command. No solver, package installation, network access or change to the normal build is required for the first two commands.

## Check the observations without Godot

Run `python3 -B verification/propellant/test_check.py` from the repository root. This optional M59-06 regression replays the first recorded 30 Hz split-collar example. Each observer row is a triple of integer part ID, hardware name and residual mass in kg. Python considers `True`, `1.0` and `1` equal inside a list. The checker compares each ID and name separately at the start, just before separation, at the cut and at the finish. Errors name the phase and the expected part.

A residual can be an integer or a floating-point measurement. The numerical tolerance applies to the comparison with the independent reference. The same residual must carry across separation exactly. A one-step floating-point change at the cut exercises this distinction. These tests cover the observation format used by [the observer](observe.gd). They add no gameplay rules, solver assumptions or required checks.

## What the solver proves

[ledger.smt2](ledger.smt2) is a hand-written model over exact real numbers. For each of five claims, Z3 finds satisfiable assumptions and then finds the assumptions together with a violation unsatisfiable. Free constants stand for arbitrary values satisfying the stated hypotheses. A final satisfiable violation exercises the same meter overwrite as the Godot mutation.

| Obligation | Meaning and production correspondence |
| --- | --- |
| `debit` | One positive stock S, nonnegative request d, payment p = min(S,d). Every tank is multiplied by (S − p)/S. Any nonnegative subset and its complement retain their proportions, never gain stock and together lose p. An earlier meter plus p preserves the ledger. A line empties exactly when d ≥ S. See [Feed.draw](../../core/propellants/feed.gd) and the sealed-pack branch of [Propulsion.fire](../../core/rigid/propulsion.gd). |
| `first-cutoff` | Given any previous admissible time interval [0,t], intersecting it with one line's stock constraint at a nonnegative constant rate produces exactly the new admissible interval, including ties and zero rate. Its upper endpoint is the largest affordable duration. |
| `bracket` | With positive stock and constant rate, a strict interior split in [low, high] preserves the shortage bracket and strictly shrinks it. The equality case selects the high side as in [Propulsion._until_empty](../../core/rigid/propulsion.gd). |
| `shared-oxidizer` | Two motors with distinct fuels and shared oxidizer have strictly positive normalized mixture fractions. If each integrated request fits its eligible stocks, the component debits sum to the active motors' combined mass. A motor missing either species charges neither. See [Feed.couple](../../core/propellants/feed.gd). |
| `separation` | For a part assigned to exactly one side, with nonnegative dry mass and residual between zero and its initial load, the two sides conserve residual, consumed and total mass. [Craft._piece](../../core/rigid/craft.gd) reconstructs consumed mass from each part's initial load minus its residual. |

Composition uses two ordinary mathematical arguments. Start with the requested interval and repeat the intersection lemma over each populated line. The result is independent of line order at constant rates. Sum the per-part identity over any finite set of distinct IDs, or over the tanks of one species. The debit lemma already includes an arbitrary previous meter and unchanged stock, so it can be applied successively to disjoint lines. These extensions use reasoning about finite sums and induction outside Z3. Correct grouping, unique physical ownership, the disjoint cut and the link from source to formulas are assumptions of the proof.

## What runs against production

[observe.gd](observe.gd) measures actual game code. [oracle.py](oracle.py) carries independent inputs and expected values. [check.py](check.py) compares them.

- **1,492 first intervals.** A complete finite grid uses 0, 1/8 and 3/8 kg in each of two ethanol, one propane and two oxygen stores, both motor orders, and durations 0, 1/256 and 1/64 s. A second grid uses two sealed Drum stores and a Kite. This gives 1,458 and 27 cases. Seven further inputs exercise a tie, either side by 2⁻⁴⁰ s, three simultaneous shortages, two disabled outlets and a 2⁻³⁰ kg residual. The test prescribes lit, fully spooled engines at full command in vacuum. It binds the actual parts and calls [Propulsion.demand, duration and fire](../../core/rigid/propulsion.gd). Python fractions compute all candidate shortage times from the original quantities and debit each tank individually. The comparison includes the duration, used mass, rate, depletion and starvation flags, individual balances and the total ledger.
- **15 complete staged flight cases.** At 30, 120 and 144 Hz a seven-part stack starts cold in force-free space apart from its engines and release impulse. Its Cinderleaf is above the collar and oxygen is below. One Fallow case closes crossfeed. Four Flume cases allow it, with full tanks, limiting ethanol, limiting oxygen and a second motor sharing oxygen from ignition. Highwind continues through the other's mid-tick cutoff in that last case. The collar releases at 0.5 s. Both bodies advance to 1 s. The observer checks exact part identities and unchanged residuals at the cut. For each piece it restores a serialized snapshot and compares one advance against a replay split after 1/32 s. The comparison covers the physical ledgers and clock, excluding unrelated trajectory fields.
- **Independent transient estimate.** At full command from rest the spool fraction is q = 1 − exp(−t/τ). Python integrates q + kq(1 − q) analytically with 50-digit Decimal arithmetic and bisects the limiting time to a 10⁻³⁶ s bracket. The [paired motor ratings](../../core/parts/paired.gd) give 50 kg/s at τ = 0.24 s, k = 0.095 and 48 kg/s at τ = 0.46 s, k = 0.18. A 2.5 kg ethanol or 3.75 kg oxygen limit charges 6.25 kg combined at about 0.2868113232022135 s. The shared case has enough oxygen throughout. This is a numerical reference for the specified examples.

## Run evidence and limits

Measured at `cf8ca68f840431cbaafedcc76a0139ccf7b7b6ed` with Godot 4.7.2 stable, and separately with Z3 4.13.3.0 via Debian's `libz3-4` package 4.13.3-1. All five logical obligations passed, as did the satisfiable overwrite control. The unmodified production runs gave these maximum absolute discrepancies.

| Observation | Mass | Time | Mass flow |
| --- | ---: | ---: | ---: |
| First intervals | 2.23 × 10⁻¹⁶ kg | 1.74 × 10⁻¹⁸ s | 2.85 × 10⁻¹⁴ kg/s |
| Integrated flights | 2.28 × 10⁻¹² kg | 1.67 × 10⁻¹⁶ s | — |

The table rounds up. The comparison uses 64 binary64 spacings at the expected scale for the first interval, initial tank mass for individual residuals, initial total mass for integrated vehicle ledgers and 0.5 s for the cutoff. These are local numerical checks for accumulation and serialization in these examples. They set no runtime limit. The hardware, clocks and test tolerances are examples subject to human review.

Z3 checks the formulas supplied here. No translation from GDScript or proof certificate checker is included. The implementation comparison trusts Python arithmetic, the observer, the installed engine, the hand-written ratings and the test harness. It does not establish a general floating-point error bound, convergence for arbitrary spool histories, correctness of the graph builder for every topology, conservation of momentum, engine performance in air or correctness of all saves. The model and finite evidence should be reviewed again if the mixture, throttle, routing or staging rules change.

# Evidence for the sandbox

An equation, a search over a finite set and a flight of the game answer different questions. This directory keeps the claims, their assumptions and the reproducible experiments together. A proof applies to its stated model. The link between that model and the game can itself be wrong.

## Run locally

From the root of a trusted checkout, use Python 3.10+ for these optional checks. Game replays need the repository's Godot editor. Set `GODOT` for a non-default executable. The claims and review checks need only Python.

```sh
python3 -B verification/test_run.py
python3 -B verification/test_replays.py
python3 -B verification/run.py --list
python3 -B verification/run.py
python3 -B verification/run.py --all
python3 -B verification/run.py --all --prove
python3 -B verification/run.py --only propellant --only meter_mutation
python3 -B verification/run.py --only authority --only inertia --only wheels
python3 -B verification/run.py --only review
python3 -B verification/run.py --only solver
```

Use `python3 tools/dev.py proof` with the same options. `--list` shows check names and local commands without starting any trials. Repeat `--only` to combine checks. Each selected check runs once in catalogue order.

| Selection | What runs |
| --- | --- |
| Default | `claims`, `coast`, `staging`, `propellant`, `meter_mutation`, `authority`, `inertia` and `wheels` use disposable databases and copies of the game core. |
| `--all` | Adds `berthing`, `editor_history`, `review` and `thermal_balance`. Each runs a positive replay and checks the exact counterexample from a deliberately broken version. |
| `--only NAME` | Runs the named check. Coast, staging, authority, inertia, wheels and the four optional replays include their controls. For a focused propellant run, select `meter_mutation` separately to include the damaged meter. |
| `--prove` | Adds all six SMT-LIB files to any selection. Use `--only solver` to run those files alone. |

Only the solver needs a local Z3 executable or library. No software is downloaded. Use `python3 -B verification/solver.py --z3 EXECUTABLE` or `--library LIBZ3` to choose a trusted installation explicitly. A repeated or empty path exits 2 before solver discovery. Omit both selectors to search for the CLI and then the shared library. For just the review replay and its own SMT model, use `python3 -B verification/review/check.py --prove --json`.

The JSON report lists the selected checks, their evidence, relevant versions and whether a solver was requested. If one fails, the runner completes the other independent checks and exits 1. Run the failed check’s `commands` locally for details. The summary includes the invalid field or process exit code when available. It rejects unexpected report fields and unrecognized tool banners, omits raw logs and summarizes unfamiliar SQLite integrity errors. Review it before sharing.

### What these experiments cover

| Risk | Mathematical claim and assumptions | Executable comparison | Failure control |
| --- | --- | --- | --- |
| [Two writers editing the same scope](claims/README.md) | P1–P4 cover normalized path prefixes, complete conflict checks, serial commits and release labels. | Exhaust a finite two-worker scheduler. Compare all reachable committed boards and commands with the production SQLite API. | Split the check from the write to produce an overlapping grant. Remove an ancestor query or use a late lock. |
| [A stale release](claims/README.md#guarded-reissues) | G1 assumes distinct guarded generations and a client that checks the receipt. | Retry each combination involving a guarded acquisition against the real ledger. | Reuse the label alone or reuse a generation. Both limitations have explicit witnesses. |
| [Losing propellant at cutoff](propellant/README.md) | Five real-number lemmas cover debits, constant-rate cutoffs, a shrinking bracket, shared oxidizer and a given partition. | Compare actual tank balances and staged flights with rational arithmetic and a separately integrated spool curve. | Replace addition by assignment in a disposable copy. Require the exact lost 0.3125 kg from the tie case. |
| [Nested stage separation](staging/README.md) | Three induction obligations for the nearest live ancestor, exclusive transfer and preservation of onboard stock. | Compare ordered cuts with graph components on every labelled rooted tree through six parts, then stage and reload three real designs. | Omit a tank or copy a dry collar. Check both the saved part identities and the rejection of a broken range. |
| [Unpowered flight](coast/README.md) | Central gravity flow, an area identity and exact elliptic transfer under the stated assumptions. | Compare live craft and map with a separate high-precision Cartesian integration. Restore before each new observation. | Reverse a velocity to preserve energy but change angular momentum. Check a finite step where energy really changes. |
| [Control handoffs](authority/README.md) | Explore 17 states and 108 requests in a controller model. | Check 39 observations across five live flight routes. | Release ascent control before rejecting a bad pitch. |
| [Mass and inertia](inertia/README.md) | Sum the second moments of tilted cylinders about the current mass centre. | Check 25 bench and flight readings through staging and restore. | Omit the Drum's parallel-axis contribution to Ixx. |
| [Wheel impulses](wheels/README.md) | Compare stored and body momentum in a common inertial frame. | Check saturation, jet torque, release and mixed commands at three rates. | Reverse the body's reaction and the drive direction separately. Require both first-tick witnesses. |
| [One-sided release](berthing/README.md) | Exhaust 90 states of a serialized model with two tugs, two collars and one saved configuration. | Compare four production traces over 108 commands, including 40 unchanged rejections and 16 exact restores. | Change only the issuing pilot's control owner on release in the model. |
| [Lost redo after rejection](editor_history/README.md) | Explore two-part draft histories through depth five. | Check 1,511 edges and 76 extra journey steps against the editor's public history operations. | Clear redo on a rejected attachment in a temporary game copy. |
| [Mixing review attempts](review/README.md) | Four properties cover receipt counts, exact completion, invalidation and stale identity under distinct attempts. | Compare 32,750 transitions with the Python decision function using synthetic receipts. Vary one field at a time in 24 separate identity probes. | Ignore the attempt ID to accept a late self-test. A separate solver witness shows the risk of reusing an ID. |
| [Heat across a joint](thermal_balance/README.md) | Solve a two-wall cooling problem with fixed capacities and one conducting joint. | Check 4,941 wall pairs including staging, resume and axial heating, then check 13 broadside readings at 120 Hz. | Omit the parent temperature update in a temporary core and detect the lost heat in part 1 at tick 1. |

The six solver files contain 20 properties and 12 separate witnesses or feasibility checks. Fifteen properties first require a feasible case, making 47 solver answers in all. The runner checks every model, solver version, obligation and answer. It also checks the fixture counts, ownership traces, coast ticks, error measurements and counterexamples in each experiment's report. A repeated JSON key, nonfinite value, unexpected failure or missing required field in these reports invalidates the run. For the analytic circle the adapter can recompute the existing scaled allowances. For aggregate propellant peaks it checks the largest existing 64-ulp allowance in each fixed fixture and unit. Only the standalone checkers have the per-observation inputs to apply tighter local allowances or evaluate position and velocity at each solved tick. Review the underlying comparisons in each checker and the expectations in `run.py`, `replays.py` or `solver.py` when changing a fixture.

These models leave important questions open. They do not prove Python, SQLite isolation, filesystem durability, Z3 itself, GDScript execution or general floating-point error bounds. A real-number identity for a partition does not prove that the correct parts were assigned to it.

### Reproduce a failure

```sh
python3 -B verification/claims/test_claims.py
python3 -B verification/claims/check.py
python3 -B verification/propellant/check.py
python3 -B verification/propellant/check.py --mutant
python3 -B verification/staging/check.py --mutant drop
python3 -B verification/staging/check.py --mutant copy
python3 -B verification/coast/test_check.py
python3 -B verification/coast/check.py --mutant
python3 -B verification/authority/check.py --mutant
python3 -B verification/inertia/check.py --drop-axis
python3 -B verification/wheels/check.py --mutant reaction
python3 -B verification/wheels/check.py --mutant drive
python3 -B verification/berthing/check.py --mutant
python3 -B verification/editor_history/check.py --mutant
python3 -B verification/review/check.py --mutant
python3 -B verification/thermal_balance/check.py --mutant
python3 -B verification/solver.py
```

Each standalone `--mutant` or `--drop-axis` command should exit 1 on its specific witness. An unrelated script error does not count.

* The meter must identify `tie.used_kg`, 0.78125 kg expected and 0.46875 kg observed.
* Staging should identify zero copies of part 5 and two copies of part 4 in separate runs.
* Coast should identify a 4,096 m/s difference in the signed velocity at a quarter turn.
* Berthing reports `nonreciprocal endpoints` after pairing launch 1 with collar 6, contact and release by launch 1.
* Editor history reports `root child undo bad_socket.can_redo expected True, observed False`.
* Review reports `mixed attempts appeared complete` after retry headless and rendered passes combine with the original attempt's production self-test.

The solver adapter checks each obligation's identity, order and complete answer sequence. Unknown, contradictory, missing or extra results fail the comparison. The solver input and checking code are reviewed source. Do not execute code or solver expressions supplied by an issue comment.

### Numerical comparisons

Run `python3 tools/check.py --suite clock_partitions` for the [display timing replay](../tests/rigid/clock_partitions.gd). It includes a real two-body separation, a selected booster, a pending fraction at a checkpoint and a delayed cutoff. Seventeen discrepancies appeared when the negative control was deliberately treated as equivalent, starting with the control at tick 232⅜. A real motion difference follows at tick 233. This is a flight test, separate from the solver.

The [coast transition study](coast/README.md#solver-transition-study) reports numerical sensitivities even if the analytic checks pass. On revision `7022a8aa`, an ellipse near escape differed from the independent solution by about 0.85 mm after 64 seconds. Use `python3 -B verification/coast/check.py --edge --json` to apply the experiment's stricter diagnostic comparison. It is expected to flag this case on that revision. See [#54](https://github.com/NightTrek/open-space-program/issues/54) for implications for existing checkpoints.

## Remaining questions

| Domain | Starting question | Follow-up |
| --- | --- | --- |
| Rigid assemblies | What happens to momentum, energy and coupled systems beyond the proved partition? | [#42](https://github.com/NightTrek/open-space-program/issues/42) |
| Orbital propagation | Can the elliptic transition be improved without invalidating old coast anchors? | [#43](https://github.com/NightTrek/open-space-program/issues/43) and [#54](https://github.com/NightTrek/open-space-program/issues/54) |
| Persistence | What survives interruption between validation, backup and replacement? | [#44](https://github.com/NightTrek/open-space-program/issues/44) |
| Berthing | Do exclusive, reciprocal pairings survive beyond the fixed hardware and serialized commands in the model? | [#45](https://github.com/NightTrek/open-space-program/issues/45) |
| Time and focus | Are identical control schedules and restored craft equivalent at common solved ticks? | [#34](https://github.com/NightTrek/open-space-program/issues/34) and [#36](https://github.com/NightTrek/open-space-program/issues/36) |
| Interface | Can keyboard focus leak through a modal and command a live vessel? | [#46](https://github.com/NightTrek/open-space-program/issues/46) |
| World measurements | Do coordinates, elapsed time, atmosphere samples and control inputs refer to the same body and epoch? | [#50](https://github.com/NightTrek/open-space-program/issues/50) |

For a new experiment, describe the property, failure consequence, state and transitions, environment assumptions and a known counterexample. Give the correspondence to a real implementation, independent oracle and smallest command that reproduces a discrepancy. Separate proofs from finite exploration, numerical samples, performance measurements and human judgments such as usability. Report what's left unverified. Keep experiments independent so another team can run just one.

Use [the board](https://github.com/NightTrek/open-space-program/issues/29) to coordinate shared changes. These experiments supplement the [full release verification](../docs/10-verification.md). They add no build dependencies or new acceptance thresholds. See the [proposal](../docs/proposals/board.md) before considering any additional gate.

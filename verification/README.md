# Evidence for the sandbox

An equation, a search over a finite set and a flight of the game answer different questions. This directory keeps the claims, their assumptions and the reproducible experiments together. A proof applies to its stated model. The link between that model and the game can itself be wrong.

## Run locally

From a trusted checkout, run these optional checks with Python 3.10+ and the repository's Godot editor. Use `GODOT` for a non-default executable.

```sh
python3 -B verification/test_run.py
python3 -B verification/run.py
python3 -B verification/run.py --prove
```

The second command uses disposable databases and a temporary copy of the game core. It needs no solver. The third also checks all five specified SMT-LIB files with a local Z3 executable or library. No software is downloaded. A missing solver fails a requested proof run. Use `python3 verification/solver.py --z3 EXECUTABLE` or `--library LIBZ3` to choose a trusted installation explicitly.

The JSON report lists the Python, SQLite and Godot versions, independent checks, deliberate failure controls and whether a solver was requested. Each check has a status. A failed check exits nonzero after the other independent checks run. Inspect failures with the underlying commands below. The summary omits raw process output. Review it before sharing.

### What these experiments cover

| Risk | Mathematical claim and assumptions | Executable comparison | Failure control |
| --- | --- | --- | --- |
| [Two writers editing the same scope](claims/README.md) | P1–P4 cover normalized path prefixes, complete conflict checks, serial commits and release labels. | Exhaust a finite two-worker scheduler. Compare all reachable committed boards and commands with the production SQLite API. | Split the check from the write to produce an overlapping grant. Remove an ancestor query or use a late lock. |
| [A stale release](claims/README.md#guarded-reissues) | G1 assumes distinct guarded generations and a client that checks the receipt. | Retry each combination involving a guarded acquisition against the real ledger. | Reuse the label alone or reuse a generation. Both limitations have explicit witnesses. |
| [Losing propellant at cutoff](propellant/README.md) | Five real-number lemmas cover debits, constant-rate cutoffs, a shrinking bracket, shared oxidizer and a given partition. | Compare actual tank balances and staged flights with rational arithmetic and a separately integrated spool curve. | Replace addition by assignment in a disposable copy. Require the exact lost 0.3125 kg from the tie case. |
| [Nested stage separation](staging/README.md) | Three induction obligations for the nearest live ancestor, exclusive transfer and preservation of onboard stock. | Compare ordered cuts with graph components on every labelled rooted tree through six parts, then stage and reload three real designs. | Omit a tank or copy a dry collar. Check both the saved part identities and the rejection of a broken range. |
| [Unpowered flight](coast/README.md) | Central gravity flow, an area identity and exact elliptic transfer under the stated assumptions. | Compare live craft and map with a separate high-precision Cartesian integration. Restore before each new observation. | Reverse a velocity to preserve energy but change angular momentum. Check a finite step where energy really changes. |

The five solver files contain sixteen properties and ten separate witnesses or feasibility checks. The report checks each expected model, solver name, obligation and answer. A repeated JSON key, a nonfinite value, a failure status or a missing group of observations also invalidates the run. The proof files are executable specifications of a model. Reviewing the model and its correspondence to the game is still necessary.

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
python3 -B verification/solver.py
```

The four standalone `--mutant` commands should each exit 1 on their specific witness. The meter must identify `tie.used_kg`, 0.78125 kg expected and 0.46875 kg observed. Staging should identify zero copies of part 5 and two copies of part 4 in separate runs. Coast should identify a 4,096 m/s difference in the signed velocity at a quarter turn. An unrelated script error does not count. The solver adapter checks each obligation's identity, order and complete answer sequence. Unknown, contradictory, missing or extra results fail the comparison. The solver input and checking code are reviewed source. Do not execute code or solver expressions supplied by an issue comment.

### Numerical comparisons

Run `python3 tools/check.py --suite clock_partitions` for the [display timing replay](../tests/rigid/clock_partitions.gd). It includes a real two-body separation, a selected booster, a pending fraction at a checkpoint and a delayed cutoff. Seventeen discrepancies appeared when the negative control was deliberately treated as equivalent, starting with the control at tick 232⅜. A real motion difference follows at tick 233. This is a flight test, separate from the solver.

The [coast transition study](coast/README.md#solver-transition-study) reports numerical sensitivities even if the analytic checks pass. On revision `7022a8aa`, an ellipse near escape differed from the independent solution by about 0.85 mm after 64 seconds. Use `python3 -B verification/coast/check.py --edge --json` to apply the experiment's stricter diagnostic comparison. It is expected to flag this case on that revision. See [#54](https://github.com/NightTrek/open-space-program/issues/54) for implications for existing checkpoints.

## Remaining questions

| Domain | Starting question | Follow-up |
| --- | --- | --- |
| Rigid assemblies | What happens to momentum, energy and coupled systems beyond the proved partition? | [#42](https://github.com/NightTrek/open-space-program/issues/42) |
| Orbital propagation | Can the elliptic transition be improved without invalidating old coast anchors? | [#43](https://github.com/NightTrek/open-space-program/issues/43) and [#54](https://github.com/NightTrek/open-space-program/issues/54) |
| Persistence | What survives interruption between validation, backup and replacement? | [#44](https://github.com/NightTrek/open-space-program/issues/44) |
| Berthing | Are port pairings exclusive and reciprocal after rejected commands and retries? | [#45](https://github.com/NightTrek/open-space-program/issues/45) |
| Time and focus | Are identical control schedules and restored craft equivalent at common solved ticks? | [#34](https://github.com/NightTrek/open-space-program/issues/34) and [#36](https://github.com/NightTrek/open-space-program/issues/36) |
| Interface | Can keyboard focus leak through a modal and command a live vessel? | [#46](https://github.com/NightTrek/open-space-program/issues/46) |
| World measurements | Do coordinates, elapsed time, atmosphere samples and control inputs refer to the same body and epoch? | [#50](https://github.com/NightTrek/open-space-program/issues/50) |

For a new experiment, describe the property, failure consequence, state and transitions, environment assumptions and a known counterexample. Give the correspondence to a real implementation, independent oracle and smallest command that reproduces a discrepancy. Separate proofs from finite exploration, numerical samples, performance measurements and human judgments such as usability. Report what's left unverified. Keep experiments independent so another team can run just one.

Use [the board](https://github.com/NightTrek/open-space-program/issues/29) to coordinate shared changes. These experiments supplement the [full release verification](../docs/10-verification.md). They add no build dependencies or new acceptance thresholds. See the [proposal](../docs/proposals/board.md) before considering any additional gate.

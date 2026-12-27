# Can a retry borrow an earlier result?

Suppose headless and rendered verification pass on a retry. The production self-test from the previous attempt finishes late. All three results name the same base, PR head and assembled tree. Combining them would hide the untested mode on the retry. This optional [M59-02 experiment](https://github.com/NightTrek/open-space-program/issues/100) checks that the [decision function](../../tools/review_evidence/state.py) catches that mix.

Run from the root of a trusted source tree with Python 3.10 or later. These experiments use synthetic records and need no Git history, network or Godot installation.

```sh
python3 -B verification/review/test_review.py
python3 -B verification/review/check.py --json
python3 -B verification/review/check.py --prove --json
python3 -B verification/review/check.py --mutant
```

The first three commands should succeed. Only `--prove` needs a local Z3 executable or library. The [existing adapter](../solver.py) checks every solver answer and label in order. A requested proof fails if the solver is absent or returns unexpected output.

The final command should exit **1** on this exact trace. The checker first compares the unmodified decision function with the model. It then deliberately substitutes the current attempt ID on every receipt. A discrepancy in the unmodified function, an unexpected witness or a missing control produces exit **2**.

```text
FAIL mixed attempts appeared complete
replace original with retry and keep bundle
retry headless pass
retry rendered pass
original production-self-test pass
```

The expected decision reports one stale receipt and a missing production self-test. The mutation reports a complete bundle. The ordinary run also requires this control and records both decisions in its JSON.

## What the decision means

The caller supplies the current base commit, head commit, tested tree and attempt independently of the receipts. Git object IDs are full lowercase hexadecimal strings of one width, 40 or 64 characters, excluding null IDs. Attempt IDs are opaque nonblank strings compared exactly. An invalid expected intake raises `ValueError`.

The function reads the entire submitted bundle. It counts malformed receipts first, including unrecognized modes and non-Boolean results. Every well-formed record with a different identity counts as stale. Only matching receipts contribute to the three mode counts. A missing mode has no current receipt. A failed mode has at least one current failure. A duplicate mode has more than one current result, even if they agree. One mode can be both failed and duplicated.

A complete bundle has exactly one successful receipt for each mode and no other entries. Adding a missing pass can complete a clean partial bundle. Adding a failure to a complete bundle invalidates it. A later pass cannot erase that failure. Recompute against the current intake whenever it changes. Use a fresh attempt ID and a fresh bundle on a retry, even after reverting to an earlier revision. Keep earlier failures available for review.

## Which schedules were checked?

The [independent model](model.py) compares the length and set of records directly with the three required successes. The [checker](check.py) turns each synthetic event into an input for the real Python function. It compares all decision fields on the empty bundle and every outgoing edge from a shortest representative of each reachable state.

The four successive intakes are the original, a retry of the same revision, a different revision and a return to the original revision. Each has a distinct attempt ID. On replacement the scheduler can retain or clear the submitted bundle. Success or failure in any mode can arrive repeatedly from any intake already issued. A malformed record can arrive at any time. Both orders of a result racing a replacement are possible.

For each mode, five cases distinguish absence, a single pass or failure, repeated passes and repetitions including a failure. The state also tracks the intake and the presence of malformed and stale records. The first intake has no older producer. This gives `5³ × 2 × (1 + 2 × 3) = 1,750` states. Future events cannot turn stale records into current ones under the distinct-attempt assumption. The search stops when no new state remains. It compares the exact diagnostic counts on the representatives and their outgoing edges, without enumerating every possible history or count.

The run covered **32,750 transitions**, including 2,500 replacements. Four states were complete. Of the 70 transitions out of those states, all invalidated completeness and 12 added a late current failure.

Every replacement changes the attempt ID. A broken implementation that checked only the attempt could therefore survive this search. The checker also runs **24 separate Python comparisons**. Start with three passes and change just one field on one receipt. Try the base, head, tree and attempt, each of the three modes and both Git ID widths. Each bundle must be incomplete with exactly one stale receipt and its mode missing. For example, a self-test for a different tree cannot finish the current bundle even if it carries the expected attempt ID.

These comparisons run before the deliberate control and stay outside the JSON scheduler totals. A mismatch exits 2 and identifies the field, mode and width. The checker compares diagnostic types as well as values, so Boolean flags cannot stand in for receipt counts. The [unit tests](test_review.py) also permute arrivals, check malformed inputs and challenge the controls.

## What does Z3 establish?

The [SMT-LIB model](intake.smt2) uses integers as identity symbols and unbounded integer counts. Each of the first four queries requires a feasible case (`sat`) and rules out a violation (`unsat`). Both controls require `sat`. The checked run used Z3 4.13.3.0 through its C API.

| Query | Claim or witness |
| --- | --- |
| `accounting-step` | The empty bundle and every append preserve the relation between the decision counters, total input count, and successful matches in each mode. |
| `exact-bundle` | Under that relation, completeness is equivalent to exactly three inputs with a successful match in every mode. This specification is independent of arrival order. |
| `invalidation` | A duplicate, failed, malformed or stale record prevents completion under any further appends with the same expected intake. |
| `superseded` | A well-formed receipt differing in any identity field increments only the stale count and leaves the bundle incomplete. |
| `ignore-attempt-witness` | Dropping the attempt comparison admits the late self-test in the example. |
| `reuse-attempt-witness` | Reusing an attempt ID on an identical revision defeats even the full comparison. |

These are proofs about the formulas. The finite replay tests the correspondence with Python. The model assumes correct receipt parsing, an independently current intake, distinct attempts and honest associations between results and tested artifacts. It cannot detect a forged receipt, an omitted failure, a stale snapshot supplied as current or a change after comparison. It establishes no approval, merge policy, game correctness or hardware performance. See the [integration checks](../../docs/10-verification.md) for what still needs to run on the combined revision.

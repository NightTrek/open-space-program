# Verifying local contributor claims

**M49-02 · Pending human review.** This optional check examines the [local claim board](../../docs/agent-coordination.md). It introduces no claim requirement, merge check, contributor limit or runtime dependency. The workers and paths below are synthetic.

Run from the repository root with the project's usual Python and SQLite. A source archive works. The checker uses fresh temporary databases and supplies synthetic branch and revision metadata. It never consults a live claim board or runs Git.

```sh
python3 verification/claims/test_claims.py
python3 verification/claims/check.py
```

Failures exit nonzero. A scheduling violation includes its shortest event trace. The report also includes an intentionally broken model and two observations outside the safety claim. It is normal to see those witnesses alongside passing checks.

## What was proved

The optional [SMT-LIB script](claims.smt2) is independent of the Python checks. With Z3 installed, run

```sh
z3 -smt2 verification/claims/claims.smt2
```

The following results were checked with Z3 4.13.3. An `unsat` result rules out a counterexample to the stated formula. A `sat` control requires a witness. An error, unknown result, missing answer or different sequence leaves the corresponding claim unverified.

| Query | Expected | Meaning |
| --- | --- | --- |
| P1 | unsat | A prefix-index hit implies one path contains or equals the other. |
| P2 | unsat | Every overlap has a matching row at one of the two endpoints. |
| C1 | sat | Omitting the leaf filter can report unrelated siblings as conflicting. |
| P3 | unsat | One serial change preserves pairwise exclusion. |
| P4 | unsat | A release cannot remove a record with another label. |
| C2 | sat | A second disjoint grant can coexist with the first. |
| C3 | sat | Skipping one holder check permits simultaneous overlapping grants with distinct IDs. |

**Paths.** Model a normalized nonempty path as a finite sequence of integer component symbols. Depth and alphabet size have no fixed bound. Index every nonempty prefix of the held path. Mark only its endpoint as a leaf. A request searches each of its own prefixes, requiring a held leaf unless searching the request's endpoint. P1 checks an arbitrary row. P2 constructs a matching row. For multiple paths, a collision is the union over all held and requested pairs. Literal task equality is a separate collision.

**Serial changes.** A record includes an immutable task key, owner label and scopes at acquisition. Records with the same task key may represent different revisions. A board is a predicate over arbitrary records. Conflict is symmetric, covering equal keys and any scope overlap. The initial empty board satisfies pairwise exclusion. For two arbitrary distinct records, P3 assumes their pre-state is safe. A grant checks every live record, so the proof can use the guard for either chosen record and the candidate. A release removes records matching both key and label. Rejections and rollbacks leave the board unchanged. P3 establishes the induction step, so any sequence of these serial changes preserves exclusion.

The proof assumes a complete, current index and a single serial order of committed writers. It proves properties of these formulas. Python parsing, SQL triggers, isolation, filesystems, process failure and fairness need separate evidence.

## What was exhaustively explored

[model.py](model.py) uses a direct component-list comparison as its sequential specification. Its scheduler separately constructs prefix rows and checks endpoint flags. It searches to a fixed point with no event-depth cutoff.

| Task | Declared path lists |
| --- | --- |
| Hull | `ship/` |
| Port | `./ship//port` or `shipyard` on a different branch |
| Fin | `ship/fin` |
| Bundle | `ship/port`, `ship/port/rib` and `shipyard/notes` together |

Two worker slots can each use either label, `blue` or `red`, including simultaneous equal labels. Each slot issues one of five claims or four releases per label, with one outstanding command per slot. Each step schedules one slot to issue, begin, check and stage or refuse, then commit or roll back. A competing begin waits while the writer holds its transaction. The board remains at its last commit until publication. Refusals and commits are checked against the serial contract. Aborts and blocked attempts publish nothing.

At the reviewed revision the search reached 31,407 states and 102,828 transitions, including 20,520 blocked attempts and 3,192 rollbacks. The 27 reachable committed boards exactly equal the independently enumerated conflict-free subsets. This covers arbitrary repetitions in that finite domain. Timeouts, an unbounded population of pending callers and operating-system schedules are outside the search.

**Negative control.** Releasing the writer lock between a successful check and its write admits the following shortest trace. Both claims have distinct primary keys. The parent and child cannot both hold the scope under the real contract.

```text
w1 issue blue claim Hull ship
w1 begin blue claim Hull ship
w1 stage blue claim Hull ship
w2 issue red claim Port ship/port
w2 begin red claim Port ship/port
w2 stage red claim Port ship/port
w1 commit blue claim Hull ship
w2 commit red claim Port ship/port
```

## What was tested on the implementation

[sqlite_board.py](sqlite_board.py) exercises [claims](../../tools/work/claims.py), [ledger](../../tools/work/ledger.py) and [scopes](../../tools/work/scopes.py). The reviewed run used Python 3.12.14 and SQLite 3.53.1.

- All 27 boards × 18 commands agreed through `claims.change_claim`. That gave 84 commits and 402 refusals. The checker compares receipts, existing records, conflict details, labels, trie owners, indexed rows and dirty keys. A release can come from a branch that retired the task.
- Each successful edge was separately rolled back through the real ledger. A second zero-timeout connection tried `BEGIN IMMEDIATE` before and after each private update. All 168 attempts were blocked. An independent reader saw the prior records until commit. These are deterministic transaction probes, not a replay of every scheduling step on concurrent OS processes.
- The scope matrix covers 2,025 ordered pairs of 45 spellings and 10 invalid inputs. It includes normalized aliases, Unicode, case, literal wildcard characters, exact matches and siblings. The legacy fixture exercises an aborted first migration, a successful migration and four dirty-key refreshes.
- [Seven focused tests](test_claims.py) include isolated mutations. Removing an ancestor check or substituting a deferred writer lock makes the corresponding implementation check fail. The existing `python3 tools/test_tasks.py` separately exercises processes in disposable Git worktrees.

## Guarded reissues

The [optional generation check](../../docs/proposals/claim-generations.md) compares a release with the current row inside the writer transaction. The original model and its 486 actions retain the default unguarded protocol. A separate API replay checks the three transitions with at least one guarded acquisition. For the same task and label, the first receipt works on the original claim. Its retry is refused on the replacement. The replacement survives unchanged and its own receipt succeeds.

Run `z3 -smt2 verification/claims/generations.smt2` for the separate [generation argument](generations.smt2). The expected answers are `unsat sat sat sat`. G1 rules out a valid release matching a later claim across modes or with a different guarded generation. G2 and G3 exhibit the limits when both are unguarded or a generation repeats. G4 checks that the original guarded command can succeed under the distinctness assumption. The formula assumes an updated releasing client reading the current record. It does not establish generator uniqueness or protect against an old client.

## Two boundaries worth reviewing

1. **A label is reusable.** Blue claims Port under `ship/port`, releases it, and claims Port again under `shipyard`. Replaying the first release clears the second assignment. The label still matches, so P4 holds. The default unguarded receipt has no acquisition identifier to distinguish retries. Check the current assignment before repeating a stale handoff.
2. **Legacy SQL conflict policies could interfere with dirty marking.** Before the trigger upgrade, on an indexed board holding one claim, an idempotent `UPDATE OR ABORT claims SET data=data` and a same-ID UPSERT each produced `UNIQUE constraint failed: changed_claims.id` on the tested SQLite. Both update triggers target the same dirty key. The outer conflict policy can override the inner `INSERT OR IGNORE`. The ordinary update succeeded. With the new triggers both statements succeeded. Any remaining errors appear with the exact statements in the report. The UPSERT observation is conditional on SQLite support.

These observations are reported independently so fixing either behavior does not break the verifier. Any proposal to change release identity or migrate stored triggers needs its own review. The board describes literal declared paths on a shared local database. It cannot authenticate contributors, infer undeclared edits, coordinate independent stores or ensure that waiting work eventually runs.

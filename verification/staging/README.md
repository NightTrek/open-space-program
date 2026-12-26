# One owner per part across a stage

A tank must remain aboard one physical vehicle, with its remaining contents, even when its parent and a second collar inside its branch release together. Mass alone misses some errors. In the example below a duplicated dry collar leaves the propellant total unchanged.

This optional [SIM-01](../../docs/03-flight.md#sim-01--state-and-time) experiment separates a proof for finite trees, a bounded search and three executions of the game core. It adds no gameplay limits or build requirements.

## Run offline

From a trusted checkout, use Python 3.10+ and the usual Godot 4.7.2 stable editor. Set `GODOT` or use `--godot EXECUTABLE` to choose another local path.

```sh
python3 -B verification/staging/check.py --json
python3 -B verification/staging/check.py --bounded-only --through 5
```

The first command runs all three trials, checks both failure controls and explores tree sizes 1 through 6. It exits nonzero on any discrepancy. The second runs only the Python explorer. Raising `--through` increases work rapidly. Neither command needs a solver or downloads anything.

For the optional symbolic checks, run `z3 -smt2 verification/staging/ownership.smt2` with a local Z3 installation. The expected answers are below. The formulas and proof should be reviewed again if the release order or representation changes.

## A five-part flight and two counterexamples

Both collars release in stage 1. Each becomes the root of its own branch when its edge to its parent disappears.

```text
1  Pod
└─ 2  Outer collar
   └─ 3  Ethanol, 750 kg
      └─ 4  Inner collar
         └─ 5  Oxygen, 675 kg
```

| Result | Continuing | Inner output | Outer output | Stock |
| --- | --- | --- | --- | ---: |
| Correct | 1 | 4, 5 | 2, 3 | 1,425 kg |
| Drop the inner child | 1 | 4 | 2, 3 | 750 kg |
| Keep a copy of the boundary | 1 | 4, 5 | 2, 3, 4 | 1,425 kg |

The controls in [observe.gd](observe.gd) damage separate snapshots of this real staged flight. Each body in either candidate must still load as an individual craft. The full range must reject the candidate and leave its current snapshot byte-for-byte unchanged. Python independently checks the recorded multiplicities. To surface a control as a failure, run either command.

```sh
python3 -B verification/staging/check.py --mutant drop
python3 -B verification/staging/check.py --mutant copy
```

Each should exit **1** with its corresponding diagnostic. Other errors do not count as detection.

```text
FAIL five.drop.part[5].copies expected 1, observed 0
FAIL five.copy.part[4].copies expected 1, observed 2
```

## Proof for arbitrary finite rooted trees

Consider one body of one launch. Its finite set of vertices V has distinct positive part IDs. Every vertex except the root r has one parent, and following parents always reaches r. Parts in other bodies of the launch have disjoint IDs. The input C is a subset of non-root vertices whose parent edges are to be cut. In the game these are enabled, unreleased collars at the selected stage. Assume each requested separation can build both bodies. The stage takes no integration time and performs no stock transfer or burn. Each successful split copies each row to exactly the indicated side and changes the parent of the new root to zero. A stock is a nonnegative amount attached to an ID, including any disabled or empty tank.

**Claim.** For every vertex v, its final owner is the last member of C on the path from r to v, counting v itself, or r if the path contains none. This is the unique root of its connected component after removing the selected edges.

**Argument.** Freeze the input child lists. Process C in decreasing depth, with equal-depth ties in increasing ID order. Let D be the processed cuts. Induct on the number processed, starting with D empty and every vertex owned by r. For the next cut c, no vertex on the path to its parent lies in D. Thus c and its parent are still in the continuing body.

Traverse from c through the frozen child lists, following only children still in the continuing body. Because each vertex has one parent, there is exactly one downward path to each descendant. The traversal reaches exactly the vertices below or equal to c with no D vertex on that path. An earlier cut on that path removed its entire remaining branch, so the first missing child blocks the path. Elsewhere the old owner is unchanged.

For each reached vertex, c becomes the last marked vertex on its path. Every previously emitted descendant already has a deeper marked ancestor or is itself marked. All other paths omit c. Moving just the reached rows therefore gives the stated owner rule for D together with c. The original root remains and c heads a nonempty new body. This completes the induction. There are exactly 1 + |C| bodies, their memberships are pairwise disjoint, and their union is V. Equal-depth cuts lie on different branches, so their order affects piece indices only in this ownership model.

Summing the unchanged rows over this partition gives the original stock, separately for every resource or chosen subset of IDs. A later stage on any output replaces just that body by another partition. All other bodies keep their members. A round trip preserving the owner, ID, parent and stock of every row preserves the same invariant. Whether a real checkpoint does so is an implementation question.

### Checked induction steps

[ownership.smt2](ownership.smt2) uses exact integers, Booleans and reals. Owner 0 abbreviates the continuing root for this stage. At a vertex, `old` is the nearest D mark, `visit` means the live traversal reached it and `goal` is the nearest mark after adding c. The relation `matches` says traversal reaches only live rows and replacing their owners by c agrees with the independent path rule.

| Obligation | Answers | Meaning |
| --- | --- | --- |
| `staging-root` | sat, unsat | The root has no mark and is never visited. |
| `staging-step` | sat, unsat | Given the relation at a parent, the local marking and traversal recurrences establish it at any child. |
| `staging-transfer` | sat, unsat | Exactly one of previously emitted, staying or moving holds, with the expected owner and unchanged stock. |
| `stale-link-witness` | sat | Following a frozen link into an already emitted child can give two copies. |

Each pair checks consistent hypotheses first, then asks for a violation. The induction over paths and cuts, the correspondence between traversal and the tree, and the finite sum are mathematical arguments above. The solver checks local formulas supplied by hand. It does not execute or verify GDScript.

## Finite search

[model.py](model.py) generates every parent vector on IDs 1 through n with one root and no cycle. It checks the count independently against the number of labelled rooted trees, $n^{n-1}$. For each of the $2^{n-1}$ edge subsets, it compares ordered live traversal against merging the endpoints of every uncut edge as an undirected graph. Sizes 1 through 6 give **8,477 trees, 259,385 cut sets and 642,886 individual releases**. A three-part chain with both edges cut already exhibits the stale-link fault if traversal omits the membership test. This search covers topology and ownership only.

## Implementation evidence

[check.py](check.py) creates a disposable Godot project with the current core scripts, no player profile and no reference owners. One process imports blueprints in reverse row order, launches through [Runway](../../core/flightline/runway.gd), commands stages and writes [Wire](../../core/storage/wire.gd) JSON. A fresh process restores each range, exercising [Records.read](../../core/flightline/records.gd). [Flight](../../core/flightline/flight.gd) appends the pieces delivered by [Craft.stage and detach](../../core/rigid/craft.gd), which use [Assembly.child_index and branch](../../core/rigid/assembly.gd).

| Trial | Coverage |
| --- | --- |
| `five` | Both nested cuts above. The controls preserve local readability while breaking global ownership. |
| `siblings` | A nested Flume releases before two same-depth siblings. Two adjacent IDs at 2⁵³ and 2⁵³ + 1 must survive distinctly. A disabled collar stays, a disabled tank carries 900 kg, and an empty tank keeps its ID. |
| `powered` | A Cinderleaf draws ethanol and oxygen across feed-through collars. At 0.53125 s, tick 63 plus 0.75 pending, one collar releases. The restored, focused fragment stages again without advancing time. This last result also round-trips through JSON in the second process. |

The checker compares piece order, exact ID multiplicities and memberships, parents, release flags, hardware, enablement, stage, fill, tick and phase. It compares binary64 stock bits by ID and recomputes each fuel readout in stable ID order. It sums the observed stocks as exact rationals before rounding for display. JSON reports use decimal strings for member IDs. The powered trial takes the measured partially depleted stores immediately before the cut as its reference. It makes no prediction about how much fuel a burn should consume.

These traces use the actual reader and solver on the given examples. They leave arbitrary checkpoint corruption, disk interruption, all other attachment trees in Godot, numerical failure of a split, momentum, feed accuracy and the UI outside the claim.

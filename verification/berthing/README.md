# Docking ownership and retries

[Issue #45](https://github.com/NightTrek/open-space-program/issues/45) asks whether two chasers can claim the same collar. A one-sided release would leave one pilot able to steer while its partner still sees a rigid joint. This optional experiment checks the [range's handoff rules](../../docs/proposals/coupled-range.md). It changes no flight rules or release gates.

## Reproduce

From the repository root, use Python 3.10+ and Godot 4.7.2 stable. Set `GODOT` to the editor path if needed. The first two commands use only the standard library. The third runs Godot headless with a disposable user directory.

```sh
python3 -B verification/berthing/test_model.py
python3 -B verification/berthing/check.py --model-only
python3 -B verification/berthing/check.py
python3 -B verification/berthing/check.py --mutant
```

Only the last command should exit 1. Require the exact three-step failure below. A missing engine, script error or different counterexample is a failed check.

## Model and bounds

[model.py](model.py) has three fixed launch IDs. Plover launches 1 and 3 each offer part 2. Beacon House launch 2 has front and rear collars 2 and 6. Part 1 is a non-collar. A part number only identifies hardware within its launch.

Each live slot records `[local part, partner launch, partner part, control owner]`. A free slot is `[0, 0, 0, "manual"]`. An approach reserves both primaries even before contact. A physical release opens the joint and retains both reservations. The state also holds one optional copy of the complete slot array.

| Input | Effect |
| --- | --- |
| `pair` | Either tug requests part 2, 6 or 1 on launch 2. Both flights must be free and the requested part must be a collar. Both owners become `berthing`. A replay or a claim on the same flight's other collar is rejected. |
| `contact` | An observed successful latch is available during an open approach. Both owners become `locked`. |
| `release` | Either locked member can return both owners to `berthing`. A second release is rejected. |
| `end` | Either member of an open approach can free both primaries. |
| `manual` | Independent takeover ends an open approach. It succeeds on a free primary and fails on a locked one. |
| `save`, `restore`, `damaged` | Save replaces the slot. Restore replaces live state from that slot. An absent save or a malformed restore is rejected. |

The search checks each enabled edge from every reachable state, including self-loops and repeated commands. No two slots may name the same partner launch. Each occupied slot must have a distinct partner pointing back with the two port IDs swapped and exactly the same owner. Rejection must preserve the entire live and saved state. Only save changes the saved copy.

There are nine legal live configurations, one free and eight from two tugs × two collars × two controller states. The saved slot has those nine possibilities plus empty. Breadth-first exploration from free with no save reaches exactly the independently enumerated **90 states**. Each has 18 requests, plus one contact edge in each of 40 open states. The resulting **1,660 transitions include 1,059 rejections**. This covers arbitrary finite histories in this model, with serialized operations and successful storage assumed for valid saves.

## Shortest counterexample

The mutant updates only the issuing pilot's control owner on release. The breadth-first search reports `nonreciprocal endpoints` after the following unit-cost steps.

1. `["pair", 1, 6]` attaches the approach controller to launch 1 part 2 and launch 2 part 6.
2. `["contact", 0, 0]` locks both. Zero denotes an unused argument.
3. `["release", 1, 0]` leaves launch 1 at `[2, 2, 6, "berthing"]` and launch 2 at `[6, 1, 2, "locked"]`.

The defect needs a successful release. From the initial state, a pair and a contact are both necessary before any release can succeed. No shorter trace can expose it.

## Production comparison

[check.py](check.py) sends commands without reference answers to [observe.gd](observe.gd). Two rehearsals create real kit hardware. Their receivers have identical poses. The spare receiver, launch 4, retires before time advances. The selected chaser starts 0.033 m from the chosen face at 0.12 m/s inward, with zero lateral and angular errors. The competitor starts 100 m away. A 0.325 s advance at 120 Hz in a zero-gravity trial makes the [production contact solver](../../core/berthing/pair.gd) latch the pair.

After each step the adapter queries [Runway](../../core/flightline/runway.gd) from each flight. It compares `berth_ids()`, the shared pair object, both primary bodies, `control_owner()`, active pilot counts, the live face IDs and the compact session's fitting IDs and joint. The Python model checks the resulting slots and command acceptance. Focus selection precedes the measured command. Each rejection must preserve the full workshop snapshot, the range object and the current pair object. The transient rejection reason may change.

For each tug and each receiver collar the trace retries the original claim, contests both collars, requests independent control while locked, submits a duplicate berth record, restores through [Checkpoint](../../client/flightline/checkpoint.gd), releases twice and changes partners. It tests a non-collar after both primaries are free, restores the old lock over a different pairing and round-trips open and free workshops. Every valid restore uses a fresh workshop and must equal the saved snapshot exactly.

On Godot 4.7.2 stable the four traces visited all nine live configurations over **108 steps, 40 unchanged rejections and 16 exact restores**. The first rejection was step 3, replaying `pair_flights(1, 2, 2, 6)`. Launches 1 and 2 stayed at `[2, 2, 6, "locked"]` and `[6, 1, 2, "locked"]`. Launch 3 stayed manual.

These traces sample production behavior. The exhaustive result applies to the model alone. It assumes fixed hardware and valid contact events. It excludes general collision geometry, force and energy calculations, rebound, gravity changes, fuel transfer, concurrent API calls, other controllers, filesystem interruption and arbitrary corrupt saves.

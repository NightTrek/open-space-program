# Who has the stick?

A rejected takeover must leave the pilot, actuators, fuel and flight record intact. Otherwise an invalid input can silently cancel guidance or spend the rest of a maneuver. The next valid command at the same instant should give the same result as making that command directly.

Run from the repository root with Python 3.10+ and the Godot 4.7.2 stable editor on PATH. Set `GODOT` to its absolute path if needed.

```sh
python3 -B verification/authority/check.py
python3 -B verification/authority/check.py --mutant
```

The first command should exit 0. It explores [the model](model.py), then runs [the observer](observe.gd) in a temporary project containing copies of the real core scripts with a fresh home and data directories. The second command should exit 1 with this first counterexample.

```text
FAIL powered / pitch=2: rejection changed owner ascent to manual
```

The mutant omits the pitch range check before releasing the pilot in the model. The first request still reports failure, yet the primary has lost its ascent pilot. This is a one-request witness. An unrelated script error does not reproduce it.

## Finite model

At each of five checkpoints, a state records the set of named claims on flight primaries, the selected flight and the selected piece. A free primary with no claim has manual control. A shared pilot claims both primaries. Selecting a detached piece leaves its primary's claims alone. Restoring loads the fixture's original state. A round trip saves and reloads the current one.

Breadth-first search checks every outgoing request from each reachable abstract state, including rejections and self-loops. No primary can have competing claims. A shared claim must be reciprocal. Rejection preserves the entire abstract state. An accepted primary pitch must return steering to the player. The search reaches 17 states and checks 108 transitions, including 28 rejections. Depth 4 counts the longest shortest path to a state plus the request under test.

## Real flight checks

[The routes](check.py) replay representative requests through `Workshop.line`. The five starts and 34 requests give 39 observations. All vehicles come from rollout or the two-flight docking rehearsal.

| Start | Request and observation |
| --- | --- |
| Spire, 150 km eastward ascent at 3.125 s | Reject pitch 2, accept −0.5 and expect one manual event. Restore and try to arm an empty queue. Engage attitude hold, change throttle, cut, change throttle again and take the stick. |
| Spire, 100 m/s outward node at 0.3125 s | Interrupt a firing burn once. Charge its fuel through the solved tick and record manual control at the elapsed time including the pending fraction. |
| Swift, runway circuit at 2.003125 s | Release steering without cutting the live engines. |
| Spire, guided coast at 220 s | Select the released booster, refuse primary guidance there, change local pitch, reload and return to the still-guided payload. |
| Guided docking rehearsal at 26 s | Select the receiver. Refuse valid pitch while locked. Release the joint, take independent control, check both logs and return to the lead. |

The observer compares every controller flag and both docking references with the expected claims, separately from the selected owner label. Rejections preserve the exact workshop snapshot, live object identities and thrust. A transient rejection reason is allowed.

Each of the seven bad pitches has a direct control branch restored from immediately before the request. Both branches take the valid pitch without advancing. Compare all held craft inputs, ordered events, per-part fuel, burned mass, clock, ticks, impulse and pose. Compare the complete snapshots and thrust again after one solved tick. A cutoff can change thrust immediately while the vehicle keeps moving. No numeric tolerance or serialization through JSON is used for these physical comparisons.

The finite search abstracts away time, fuel and actuator values. Only the listed histories sample the real physics. This leaves other vehicles, input schedules, UI key handling, disk durability and arbitrary combinations of pilots unproved.

# Does a failed attachment cost the next redo?

Install a cockpit and a fuselage. Undo the fuselage, try an invalid socket and
press Redo. The fuselage should return with the same ID, parent, connectors,
position and settings. A successful alternative edit should discard that redo.
This optional experiment covers [#70](https://github.com/NightTrek/open-space-program/issues/70).

Run from the repository root with Python 3.10+ and Godot 4.7.2 stable. Set
`GODOT` to the editor executable if it is outside PATH.

```sh
python3 -B verification/editor_history/test_model.py
python3 -B verification/editor_history/check.py
python3 -B verification/editor_history/check.py --mutant
```

Only the last command should exit 1. It inserts `_redo.clear()` in the
rejection path of `Plan.apply` in a temporary project. Require this diagnostic
to confirm the control. A missing editor or a script error fails the experiment.

```text
root child undo bad_socket.can_redo expected True, observed False
```

That is a shortest witness in the command set. A bad socket needs an installed
root. To leave a root and a redo, at least two edits and an undo must precede
the rejection. The breadth-first search compares every shorter edge first.

## What the model predicts

[The Python model](model.py) uses a cursor in a sequence of immutable designs.
Undo and redo move the cursor. Selecting an installed part updates its current
frame without moving the cursor. A committed edit appends to the prefix ending
at the cursor. Rejected actions preserve the entire sequence and cursor.

The initial design is empty and vertical. Each frame has a bay, selection, next
ID and up to two installed IDs. The child can sit above or below the root and
has two settings, full and enabled at stage 0 or quarter full and disabled at
stage 2. Removal takes the whole subtree, selects its parent and leaves the next
ID alone. Undo restores the previous serial as well as the parts.

The search expands each distinct full history first reached in fewer than
five commands, including every outgoing edge to depth five. It places missing
parts, selects and removes installed parts, changes settings, reverses attachment
direction, tries a bad socket and a parent cycle, switches bays, walks history
and reloads valid or damaged snapshots. A damaged snapshot selects the next
unused ID. At this bound the search reaches 648 histories and compares 1,511
edges including 478 rejections. Seven longer examples add 76 prefix checks
through depth 12, including changes of direction across undo and redo.

## Correspondence with the game

[The driver](check.py) copies the working tree's core into a disposable
project. [The observer](observe.gd) replays each path from a fresh
[Plan](../../core/drafting/plan.gd). It records acceptance, the complete
blueprint and both history flags. It then undoes to the oldest frame and
redoes through the latest one. Each walk tests the rejected step at the end.
The history comparison uses the public operations exclusively.

The two [Swift parts](../../core/parts/reference.gd) are 2.5 m and 4 m long.
Axial joins put the fuselage at ±3.25 m along craft Y with identity basis.
These coordinates and the fill fractions are exact binary values. The checks
compare all snapshot fields exactly, including poses, part IDs, parentage,
connectors, stage, fill, enabled flags, selection, bay and serial.

| Action | Expected history |
| --- | --- |
| `switch` | `Plan.switch_bay` changes the bay on the current design. Undo restores the previous bay. This checks stored state and leaves the visual orientation to the UI tests. |
| `visit` | [Library.visit_bay](../../core/drafting/library.gd) files the draft, visits the opposite hall and recalls the original. Each reopened bench starts with empty history. |
| `save` then `load` | Capturing a library snapshot preserves the live cursor and both directions. Loading its JSON into a fresh library recovers the saved bench, including its selection and next ID. Neither undo nor redo survives. |
| `reload` or `damaged` | A valid JSON round trip through `Plan.restore` clears both directions. A rejected restore keeps them. |

These are experiment bounds. The search merges equivalent model histories,
so it cannot exclude path-dependent state outside the model. The longer
journeys are samples. Larger trees, symmetry, arbitrary transforms, UI input,
flight dynamics and filesystem durability remain outside this check.

Original AI-assisted verification work for M57-06 under the
[repository license](../../LICENSE). No external assets or player data.

# Flight centre navigation and selection

**M52-01 · Human review pending.** [Issue 53](https://github.com/NightTrek/open-space-program/issues/53) gives sandbox players a single place to inspect both workbenches, the fleet and a bearing. The desktop entry still opens directly in assembly. The artwork, controls and preview layout belong to Open Orbit. No new game state, save field, fleet limit or unlock is introduced.

## Decisions for review

- **Pause and resume.** Opening the centre uses the existing deck exit path. Time stops, held inputs settle, and Oriel's temporary display is put away. Returning leaves the clock paused. Preserving a running time multiplier would save a click but could fly through a maneuver while the player is still finding the controls.
- **Browse and act.** The list previews a row before switching. An immediate switch would be quicker but would change the active flight even if the player was comparing fuel or distance before saving. The existing Flight range button still takes you straight to the current vehicle.
- **Input.** The orbital mark and F1 toggle the centre. The top navigation strip consumes activation of a focused button before deck shortcuts. In the first failing case, Enter on navigation could send a command to flight. Review key placement, gamepad focus, text editing, first visits to long lists and accessibility names after opening an empty checkpoint. Existing key bindings outside navigation still apply.
- **Workshop dialogs.** Returning to the same bench with Back preserves the open dialog, its draft and its focus when available. After a pointer visit, the dialog can focus Close. Picking a bay or restoring a checkpoint instead presents the selected design afresh. Review the distinction with keyboard and controller users. An earlier build lost all the rows in the Library and an unsaved launch point after a round trip. [The regression](../../tests/sandbox/centre/return.gd) covers the Library, launch coordinates, assembly search and an explicit bay change.
- **Titles.** Single-line labels show mandatory line breaks as spaces. This keeps design IDs, fuel and mass visible when a copied title contains a Unicode separator. [The title journey](../../tests/sandbox/centre/titles.gd) follows a name from the editor to the bay, flight deck, roster, Oriel and a restored checkpoint. The original title remains editable and is saved exactly. Review readability and screen reader behavior with multilingual designs.
- **Rendering.** Both bay previews and the robot use the real 3D assets. The centre loads on first request and refreshes the fleet on entry or a rejected command. A miniature is rebuilt only for a changed design. Review first-open cost and usability with large designs. The roster currently builds one control per live body. No benchmark here establishes an upper bound on the number of ships.

## Ownership and lifetime

[The sandbox controller](../../client/sandbox/main.gd) owns page transitions and applies the selection. [The library](../../core/drafting/library.gd) supplies detached snapshots of the current bench, the last filed design for the other bay or its stock example. The centre resolves geometry on a separate plan. Previewing a design leaves undo, recency and file state untouched. Actually switching bays uses the existing library action.

[The roster](../../client/sandbox/centre/roster.gd) presents read-only rows. [The bearing query](../../core/flightline/home_bearing.gd) can read a nonfocused stage at its own solved state. The scope includes the live line, flight and body, flight number, piece and primary frame. The page checks that the current workshop and selected row still match before resolving the subject again. A restored fleet can have exactly the same numbers. A delayed request carrying the prior identities must not select the replacement. These handles stay in this process and are never saved.

## Reproduce

```sh
python3 tools/check.py --suite centre_roster
python3 tools/check.py --suite centre_input
python3 tools/check.py --suite centre_return
python3 tools/check.py --suite centre_titles
python3 tools/check.py --suite centre_day
python3 tools/check.py --rendered --suite centre_day
python3 tools/check.py --rendered --suite sandbox_day
godot --headless -- --self-test
```

[The three-session journey](../../tests/sandbox/centre/journey.gd) launches a renamed Spire, advances to 420.03125 s with three quarters of a tick pending and saves while looking at its first stage. It restores to the original primary, visits the other bay, adds Swift and opens a bearing from the coasting stage. A docking practice pair then expands the fleet to five rows. A fresh process checks scrolling, an orbital start without a ground launch, a backup and a stale choice. The test compares snapshots and checkpoint bytes. It also checks that the first view defers loading until requested. [Input tests](../../tests/sandbox/centre/input.gd) cover focus, rejected restores, navigation and held commands.

The rendered cases check named views, legibility samples and state. A human still needs to judge reading order, device ergonomics and perceived pauses on target hardware. Disabling the centre and its shortcut would leave the existing assembly, flight and checkpoint actions available without a migration. Any new binding policy, hardware target or mandatory threshold needs a [recorded human decision](../constraint-review.md).

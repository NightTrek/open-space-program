# Which Spire will I open?

On a new workshop profile, press **New rocket**. Visit **Aircraft bay**, return to **Vertical bay** and open **Library**. At the [first-launch walkthrough](https://github.com/NightTrek/open-space-program/pull/60) the same craft name appeared twice. It was easy to miss the file number when choosing between them.

![Saved Spire 01 above the Spire example and New launcher 02 marked Editing](library.png)

* **My designs → Spire 01** opens the filed design. Its number stays visible even when the name is long.
* **Examples → Spire** starts a fresh two-stage rocket. The editor files a changed design automatically when it has a selected part. Starting an example can replace a renamed empty draft. Choose **Save a new copy** first to keep that draft.
* **Save a new copy** adds a separate design to this workshop. Use the workshop save command in the top bar to keep it on disk.
* **Load prior save** replaces the workshop, including its flights. It belongs in the recovery strip away from the design list.

## Interaction and appearance

The panel groups actions by what happens to the current work. The green row has an explicit Editing label. Amber outlines mark keyboard focus. Close receives focus on open, Tab reaches Assemblies, and changing pages puts focus on the first visible file. Escape returns to Library.

The graphite sheet keeps numbered designs in a list above the examples. It grows with the list, then holds its height while paging. A thin rule separates whole-workshop recovery from the routine actions. The arrangement, labels and drawn silhouettes are original to Open Orbit. The capture comes from the production scene on Linux, Godot 4.7.2, software rendering, 1180 × 737. This view combines [the centre](https://github.com/NightTrek/open-space-program/pull/84) at `31fbe8de` with [the shared controls](https://github.com/NightTrek/open-space-program/pull/95). This is a scripted walkthrough. No player preference or completion time was measured.

## Reproduce

Run from the repository root with a display for the second command.

```sh
python3 tools/check.py --suite library_menu --phase-timeout 0
python3 tools/check.py --suite library_menu --rendered --phase-timeout 0
```

Check the empty state, the two Spire choices and page two with a long name in the three rendered images. Check the number next to a long name, the warning about replacing every flight, and the keyboard path from Close to Assemblies. The fixture uses a disposable profile. It also checks that opening, paging and dismissing preserve the workshop snapshot.

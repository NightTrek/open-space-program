# Hold a part while the catalogue changes

[M50-172 · #485](https://github.com/NightTrek/open-space-program/issues/485) · Godot 4.7.2 · Linux X11 · 1280 × 800

1. Open Spire in Vertical bay. Choose **Tanks** and search for `tank`.
   The first six results start with Flask. The vehicle has seven parts.
2. [Press and hold Flask](held.png). Scroll down one detent without
   moving the pointer. The same row now shows Mooring Long.
3. Release. No part preview should open. **#6 Cask** stays selected
   on the vehicle in both versions. With the fix it takes a fresh
   click or Enter to preview Mooring Long.

| Change | Original | Fixed |
| --- | --- | --- |
| Wheel while held | [Mooring Long inherits the press](scroll-before.png) | [The row lets go](after.png) |
| Release | [Mooring Long appears in the preview](before.png) | [The bay stays open without a preview](after.png) |

## Check the other paths

- Hold Flask, scroll down and back up, then release. Returning to
  Flask should not revive the press. At the top, a wheel up on its own
  leaves the row unchanged and a click should still work.
- Repeat the down-scroll, then start to drag. Nothing should follow
  the pointer. A new drag on Mooring Long should carry that part.
  Press Escape to cancel.
- Hold Flask and press F1. Return while still holding, move and release.
  Repeat with a release in Flight centre, then with F2 to open Floor.
  No preview should open. Choose Flask deliberately and press F1 twice.
  The existing preview should remain.

## Repeat the checks

```sh
python3 -B tools/check.py --suite catalogue_hold --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite catalogue_hold --rendered --jobs 1 --phase-timeout 0
```

The original failed six of 47 checks in each mode. The first was
`PROGRAM.catalogue_hold.click.no_swap`. A first pass fixed scrolling
but still opened a preview when the shelf disappeared. The revised fix
passed all 47 in both modes.

A separate window replay failed two of 44 rendered checks on the
original and passed all 44 with the fix. The starting frames match
byte for byte. On scrolling, only the first row changed between builds. The fixed
view before and after release is identical, so both links use one image.

These cases cover a press before a drag begins. They leave existing
drag and drop rules alone.

AI assistance was used for the fix, tests and this playtest.

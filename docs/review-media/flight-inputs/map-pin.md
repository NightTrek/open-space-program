# Optional test host only · #263

This comparison uses the expanded map and **Plan burn** mounted by `tests/sandbox/map_burn.gd`. The control is not part of the production interface. It compares the `a3b264a` source tree with the same base plus `205590dd`.

1. Release the rehearsal pair, advance 12.03125 s and pause. Click the ruler midpoint at (640, 721) and press **N** before the next redraw.
2. In Burns, set **Step** to `0.125`, click **Advance** once and press **Esc**. Click **Plan burn** without selecting a new point.
3. With #263, click the same ruler midpoint again and choose **Plan burn**.

The original pin was at T+1560.773616 s. The old action opened a draft for T+1560.898616 s after the clock advanced. With #263, that click stayed on the map. Only a fresh selection opened the new draft. Neither run scheduled or armed a burn.

The pointer follows scripted inputs. The first click and **N** share a frame. The trace also records a separate headless check of a positive time below one millisecond.

## Revisions

The optional chart host was exercised against the trees of [a3b264a5](https://github.com/NightTrek/open-space-program/commit/a3b264a5e834358185cd204d55f15db6621120b0) and [d1c7745e](https://github.com/NightTrek/open-space-program/commit/d1c7745e8962f4cbbbeb2e6e7fccb3d0aaa8d92d). The change was [205590dd](https://github.com/NightTrek/open-space-program/commit/205590dd09c85f14ebbd82c43ec07b8b4a1ae063). The first take ends at the incorrect proposal. The second continues through the new selection and its unapplied draft.

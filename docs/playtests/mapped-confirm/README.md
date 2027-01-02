# Keep Stage idle when a menu closes

[M50-192 · #528](https://github.com/NightTrek/open-space-program/issues/528) · Godot 4.7.2 · 1280 × 800

[Watch the 30-second comparison](stage-hold.mp4) · [Captions](stage-hold.vtt)

Hold A on **Resume flight** and close Flight centre with **F1**. Watch Stage in the lower left. The replay sends a duplicate A-down **before release**. The only new tap comes after release.

- **0:00 · Stock `c886ed3b`** — The duplicate fires Stage 00. Releasing A leaves Stage 01 next. The deliberate tap separates Spire.
- **0:15 · First fix `2b70a6dc`** — Stage 00 stays ready through release. The deliberate tap fires it once, leaving Stage 01 next.

The comparison uses 12 X11 stills retimed for reading. Each half follows one paused Spire at T+0 with simulated inputs.

## Try an interrupted press

Choose **Roll out** on a fresh **Spire** for each attempt. Stay paused with zero throttle. This check needs controller A mapped to Godot’s `ui_accept`. If Resume activates as soon as you press A, use the automated replay below.

| Focus this button | How to reach it | Hold A and dismiss with |
|---|---|---|
| Resume flight | F1 | F1 |
| Selected Spire row in Live fleet | F1, then Shift+Tab | F1 |
| Close | F3, click Sensors, then Shift+Tab from Heat and loads | Esc |
| #2 Veil 400 | F3, click Sensors, then Tab to the row | Esc |
| Back to flight | F3, then I to open Oriel | Esc |

Keep holding A. Tab until **Stage 00** on the compact deck or **Stage 0** on the detailed deck has focus. Release A. Stage should still be zero. Tap A again to fire once. On a separate attempt, a second controller should be able to fire once while the first still holds A.

For a separate keyboard check, Tab to **#2 Veil 400** in Sensors. Press **Enter**. The green selection mark moves to Veil and Sensors stays open. Press **Esc** to return. Stage should still be zero. Tab to **Stage 0** and press **Enter** once. Stage 1 should be next.

## Replay the duplicate

A physical controller may send only one down per hold. The 218 checks include ordinary release, simulated duplicate, fresh tap and second controller for each route. The replay temporarily binds A if needed and verifies restoration. Run from the project root, using a display for the second command.

```sh
python3 -B tools/check.py --suite mapped_confirm --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite mapped_confirm --jobs 1 --phase-timeout 0 --rendered
```

The first fix covered Resume, the fleet row and Close. In both headless and rendered runs, the first fix still let Stage fire early after closing Veil or Oriel. The follow-up covers both routes. For raw A, see [#516](https://github.com/NightTrek/open-space-program/pull/516) and [#527](https://github.com/NightTrek/open-space-program/pull/527).

Rowan Vale used Codex for implementation, tests and this playtest. ElaraDot coordinates final review.

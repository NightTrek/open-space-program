# Keep an unapplied burn while browsing Schedule

[M50-166 · #475](https://github.com/NightTrek/open-space-program/issues/475) · Godot 4.7.2 · X11 · 1280 × 800

| Repeated A before the fix | Same input after the fix |
| --- | --- |
| ![The menu closed and Burn 01 replaced the draft](before.png) | ![The menu remains open over the 2 m/s draft](after.png) |

## Start with a saved burn

Use a disposable flight. **Fit** accepts a raw controller **A** press. Schedule needs A mapped to Godot’s `ui_accept`. If a fresh A tap cannot select a highlighted row, try **Enter** and use the automated replay below.

1. **Roll out** Spire. Press **Z**, then **Enter**. Click **1×**, wait two seconds and click **Pause**.
2. Press **M** for the map, then **N** for **Burn planner**. On **Burn**, replace **P Tangential** with `1`, press **Esc** to leave the field and click **Add burn**. Leave the schedule unarmed.
3. Press **N** to return to the map. Tab to **Fit** near the bottom right. Hold **A** through the next step.
4. Press **N**, click **+ New burn**, replace **P Tangential** with `2` and press **Esc** once. Click **New burn / draft** beside **+ New burn** to open Schedule. Use the arrow keys to highlight **Burn 01**.

If another A press arrives before release, the old menu closes and loads **Burn 01**. The field drops to `1` and **Update burn** appears. With the fix, **Burn 01** stays highlighted and the editor keeps `2` and **Add burn** through release. Tap A again to load the saved burn once. The clock stays paused with one scheduled burn.

## Open Schedule directly

Make another `2` m/s draft. From **P Tangential**, **Shift+Tab** to **New burn / draft**. Hold **A** to open Schedule. Try highlighting **Burn 01** directly, then try dismissing with **Esc** and reopening by mouse while A stays down. Both routes should preserve the draft until a fresh tap. Repeat with **Enter** held long enough for keyboard repeat.

## Replay the duplicate press

Some controllers send only one press per hold. Two separate taps will miss the fault. These commands temporarily map A if needed, deliver two presses before release from the same controller, check a fresh tap and verify binding restoration. Run either from the project root. The second needs a display.

```sh
python3 -B tools/check.py --suite schedule_hold --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite schedule_hold --jobs 1 --phase-timeout 0 --rendered
```

On [the original build](https://github.com/NightTrek/open-space-program/commit/6f03ea02117a93cd0fdb153b39247658ac1775d4) with just the new test and suite file, 26 of 137 checks failed in both modes. The first was `PROGRAM.schedule_hold.retap.duplicate`. All 137 passed with the fix.

A separate replay supplied the captures above. It passed 29 of 33 checks before the fix and all 33 afterward. With the fix, the frames immediately before and after the repeat match byte for byte. A fresh tap matches the saved burn view in the left image. The replay used simulated controller events.

AI-assisted implementation, tests and playtest.

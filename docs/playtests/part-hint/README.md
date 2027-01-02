# Which capsule will Enter choose?

[M50-191 · #526](https://github.com/NightTrek/open-space-program/issues/526)

When the mouse and keyboard point to different parts, **Enter follows keyboard focus**. The pale blue outline shows where it will go. The card describes the part under the pointer.

## Keep the keyboard on Berth

1. Open Spire in the vertical bay at 1280 × 800. Move the pointer off the tray. Press **Ctrl+N** for **New launcher**.
2. With **Capsules** visible, press **Ctrl+F**, **Down**, then **Right** twice. Look for the outline around **Berth** at top right.
3. Hover over **Cuddy**, first in the second row. Check that the outline stays on Berth.

The original card offered keyboard actions on Cuddy.

![Before. Cuddy offers Enter while the outline is on Berth.](before.png)

The revised card offers **Click to choose**, **Drag to attach** and **Right-click for details**.

![After. The two-seat capsule offers pointer actions while the one-seat capsule retains keyboard focus.](after.png)

Press **Enter**. The gold corner and **Place first part · Berth** should agree. Cuddy’s card stays open until the pointer leaves.

Move off the tray. Berth’s card returns with **Tab then Enter to place · Esc to cancel**. Press **Tab** to focus placement, then **Esc** to cancel. Check that Berth has focus again.

![After moving away. Berth's card shows the keyboard commands.](keyboard.png)

Hover over Cuddy again. **Menu** or **Shift+F10** opens Berth’s specifications. **Esc** closes the sheet. Right-click Cuddy to inspect Cuddy. Neither inspection installs a part. Close the sheet and click Cuddy to preview it. A click can give keyboard focus without a visible outline.

## Try a blocked placement

Start again with stock Spire. Click **Hatch** at bottom right on the first **All parts** page. Select **Radial**. Replace the copy count with **0**. Hover over Hatch while the field keeps focus.

Look for **When this tile has focus**, **Check placement · Esc to cancel** and **Right-click for details**. Placement is disabled. The [assembly floor](../assembly-floor/README.md) should still show **Enter a positive number of copies.** Replace **0** with **2**. The Tab shortcut returns and applies when Hatch has focus. Choose **Cancel placement**.

## Reproduce the checks

Run these from the project root. Repeat both with `--rendered` on a display.

```sh
python3 -B tools/check.py --suite parts_tray --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite parts_clarity --jobs 1 --phase-timeout 0
```

With the new tests on `c886ed3b`, five checks failed in each mode. The first was `PROGRAM.tray.hover_help`. With the tray correction the two suites passed all 155 headless and 192 rendered checks. The screenshots use simulated input on Linux X11 with Godot 4.7.2.

The [tray](../parts-tray/README.md) supplies the final details line. The tests inspect accessible names and descriptions, including the selected state and keyboard actions. Speech output still needs a screen reader check.

AI-assisted implementation, testing and review.

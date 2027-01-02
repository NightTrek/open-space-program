# Hold Flask while restoring Swift

[M50-201](https://github.com/NightTrek/open-space-program/issues/29#issuecomment-8293384158) · [#548](https://github.com/NightTrek/open-space-program/issues/548)

**Use a fresh disposable profile for each trial.** **Save all** overwrites the current save and rotates its backup. To avoid touching your saves, use the automated checks below.

## Restore

1. Start on Spire with no flights. Choose **Engineering**. Press **F1**, **Tab**, **Enter** to open **Aircraft bay**.
2. On Swift, press **Ctrl+S** for **Save all**. Press **F1**, **Shift+Tab**, **Enter** to return to Spire in **Vertical bay**.
3. Press and hold the left mouse button in the middle of **Flask**, the first row under **Parts**. **Keep the pointer still** while pressing **Ctrl+O**. Wait for Swift to appear.
4. Still holding, move right about 26 pixels within Flask. Move across the vehicle view to the turquoise **+** for **Dorsal** on **#2 Swift centrebody** and release.

Swift should keep **#2** selected and **Undo** disabled. Choose **Adjust** to see **17 installed**. Return to **Attach**. A fresh drag from Flask to Dorsal should add **#18 Flask** once. **Undo** returns Swift to 17 parts.

## Compare the restored vehicle

Look at the installed count in the upper right after releasing over Dorsal and opening **Adjust**. Both runs started with the same Swift. The extra tank in the first view came from the press on Spire.

| Before the fix | After the fix |
| --- | --- |
| ![The old press attached Flask as part 18 on Swift](unwanted.png) | ![Swift has 17 parts with the centrebody still selected](restored.png) |

## Try again

- **Load backup** — Repeat the setup and save Spire once after returning to Vertical bay. Hold Flask as above and use **Ctrl+Shift+O**. After Swift appears, repeat the movement and release over Dorsal. Expect 17 installed.
- **Release in place** — Repeat steps 1–3 and let go over Flask without moving. No preview should appear. A fresh click should preview Flask. Press **Esc** to cancel.

## Automated checks

```sh
python3 -B tools/check.py --suite restore_press --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite restore_press --rendered --jobs 1 --phase-timeout 0
```

The [96 checks](../../../tests/drafting/restore_press.gd) use simulated input and temporary save files. They also cover a row changing from Towline to Flask, a missing save that leaves the original press usable, and unchanged save bytes.

The native views were captured at 1280 × 800 with Godot 4.7.2 on Linux. AI assistance was used for this change, replay and guide.

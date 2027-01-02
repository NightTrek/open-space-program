# Restoring a workshop while dragging a part

[M50-197 · #539](https://github.com/NightTrek/open-space-program/issues/539)

Use a fresh, disposable profile for each trial. Start with **Spire**, seven parts and zero flights. Open **Engineering** with all dialogs closed. On macOS, substitute Command for Ctrl.

## Restore Swift

1. Press **F1**, **Tab**, then **Enter** on **Aircraft bay**. Swift should have 17 parts. On **#2 Swift centrebody**, hover over the upper turquoise **+** to locate **Dorsal**.
2. Press **Ctrl+S** for **Save all**. Look for “Workshop saved”. Press **F1**, **Shift+Tab**, then **Enter** on **Vertical bay**. Leave Spire unsaved.
3. Left-drag **Flask** from **Parts** into the build area until the green **+ Flask** tag appears. Keep holding the mouse button. Press and release **Ctrl+O**.
4. At “Workshop restored”, Swift should replace Spire in Engineering and the tag should disappear. **Move onto Dorsal after the load**, then release. Expect 17 parts, #2 selected and **Undo** dim. If **#18 Flask** appears, record the failure and click **Undo**.
5. Drag a fresh Flask onto Dorsal. Expect one **#18 Flask**. Click **Undo** to return to 17 parts.

## Check both recovery paths

- For **Load backup**, repeat the steps with one extra **Ctrl+S** on Spire after step 2. This makes Swift the backup. Use **Ctrl+Shift+O** in step 3. Expect “Backup restored” and the same results on Swift.
- For a **missing save**, stay on Spire in Engineering. Locate **Starboard** on **#6 Cask**. Start dragging Flask and press **Ctrl+O** while holding. Expect “No valid save. Try Load backup.” Drop on Starboard. Expect **#8 Flask**. Click **Undo** to return to seven parts.

## After releasing the mouse

These native 1280 × 800 frames show the same simulated restore and release over Dorsal. Before the change, the old gesture adds a Flask to the newly loaded aircraft. The loaded mass jumps from 2.12 t to 4.10 t. With the change, the centrebody stays selected and Undo remains dim.

![Before the fix, Swift has a green tank on top and Flask 18 selected](before.png)

![After the fix, the Dorsal socket is free and the centrebody stays selected](after.png)

## Verify

```sh
python3 -B tools/check.py --suite restore_drag --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite restore_drag --rendered --jobs 1 --phase-timeout 0
```

The 66 checks in each mode use simulated input. They compare checkpoint bytes and file presence around the gesture. An on-screen edit alone cannot establish a disk change. Stills cannot show when the mouse button was released.

AI assistance was used for the tests and guide.

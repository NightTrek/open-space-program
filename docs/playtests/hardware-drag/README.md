# Leaving Assembly with a part held

[M50-189 · #524](https://github.com/NightTrek/open-space-program/issues/524) · [Silent replay](hardware-drag.mp4) · [Captions](hardware-drag.vtt)

Start each trial with Spire and zero flights in a disposable profile. Leave the workshop unsaved. **Move onto the connector after returning.** Releasing without moving can miss the bug.

## Switch bays

1. In **Engineering**, left-drag **Flask** from **Parts** until the green **+ Flask** tag appears.
2. Keep holding. Press **F1**, then **Tab** once. The amber outline moves from **Vertical bay** to **Aircraft bay**. Press **Enter**.
3. On **#2 Swift centrebody**, move to the upper turquoise **+** marked **Dorsal** and release.

On the original build this installs **#18 Flask**, raising loaded mass from 2.12 t to 4.10 t. With the fix the tag disappears at **F1**. Swift keeps 17 parts, the mass stays at 2.12 t and **Undo** stays dim.

## Try Flight range twice

Focus top-bar buttons with **Shift+Tab**. Use **Tab** first if focus disappears. Release Shift and tap **Enter** only on the intended button. Unfocused Enter can stage the rocket.

1. While dragging Flask in **Engineering**, activate **Flight range**. Assembly stays open with “Roll out a design to begin a flight.” Drop on **#6 Cask** at **Starboard**. Expect **#8 Flask**. Click **Undo**.
2. Click **Roll out**. Leave Spire paused on the pad. Press **F3** for detailed instruments, then click **Assembly**.
3. Drag Flask again. Keep holding. Use the keyboard to open **Flight range**, then **Assembly**. Now move onto **Starboard** and release. Expect seven parts, **Redo** still available and the clock at zero. The original added Flask again.

## Other checks

- Repeat the bay switch from the floor tray after searching for `flask`. Also try **F1** twice from Engineering and release over Starboard. Neither should edit the craft.
- Switch to Swift first. A fresh drop on Dorsal should install **#18 Flask**. Undo it. Single-click Flask. This preview should survive **F1** twice. **Esc** dismisses it and restores focus to Flask.

## Verify

```sh
python3 -B tools/check.py --suite hardware_drag --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite hardware_drag --rendered --jobs 1 --phase-timeout 0
```

The expanded suite passed 71/79 on `c886ed3b` with the tests added and 79/79 with the fix, both headless and rendered. An intermediate fix for Flight centre alone still failed two checks after visiting Flight range.

The silent replay uses simulated input on Godot 4.7.2 with condensed timing. The full 1280 × 800 X11 viewport appears above the captions. The original gesture starts at 0:00 and the corrected gesture at 0:10. At 0:21 it cuts to a fresh Swift for attachment and Undo. The separate Flight range check is outside the clip.

AI assistance was used for the fix, tests and guide.

# Check all six mounts on Drum

[M50-188 · #521](https://github.com/NightTrek/open-space-program/issues/521) · Godot 4.7.2 · Linux X11 · 1280 × 800

The last line on the first page of **Drum** lists the connections it accepts. The value now takes the space left by its title, with the same 15 px type and the same right edge.

## Inspect without attaching

1. Start with Spire in the vertical bay. Press **Ctrl+F** and type `drum`.
2. Press **Down** to focus the tank. Press the **Menu** key for its specifications. The gold ring should be on **Close**.
3. Look just above **Inspect in 3D** and **Compatible motors**. The last name should be **ventral**.

### Before

![Drum specifications with the last mount shortened to vent and an ellipsis.](before.png)

### After

![Drum specifications showing top, bottom, starboard, port, dorsal and ventral on one line.](after.png)

4. Press **Tab**, then **Enter** for the second page. Check the materials estimate. Tab from **Close** again and press Enter to go back.
5. Press **Esc**. The tray should keep the search term and the cyan outline around Drum. The rocket and its selected part should be unchanged.

![Drum has keyboard focus in the filtered tray. Spire remains on the stand.](return.png)

## Repeat the checks

Run from the repository root with a display for the second command.

```sh
python3 -B tools/check.py --suite detail_width --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite detail_width --jobs 1 --phase-timeout 0 --rendered
```

The same two test files on `661561e0` passed 68/73 headless and 70/75 rendered. The first failure, `PROGRAM.details.drum.bounds`, measured a 318 px value in a 313 px box. The other four failures were empty explicit accessibility names on the value labels for Drum, Needle 125, Skeg and Buckle. These checks cover the four mount patterns. They do not establish what a screen reader announces.

The change passed 73/73 and 75/75. In the Drum comparison, all 2,394 changed pixels are inside the Mounts value. Both captures after Escape match byte for byte. The replay uses simulated keyboard events and checks that inspection leaves the workshop and undo history intact.

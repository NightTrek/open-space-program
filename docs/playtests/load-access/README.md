# Follow the load through Spire

[Load paths and Applied forces](../../19-loads.md) · [M50-63](https://github.com/NightTrek/open-space-program/issues/199)

## Selection and focus

Open **Flight estimates → Load paths** in the Vertical bay. Move one part forward to **#7 Towline**. The part arrows change the traced hardware. **Prev** and **Next** above the connection list change pages along that route.

Click **#5 → #4**, then press **Tab**. A short bar stays beside Fallow 160, carrying **23.030 t**, while the focus outline moves to Kite. Press **Enter** to inspect the focused connection.

![Spire in the workshop with Fallow 160 selected and keyboard focus on Kite](load_access_stack.png)

Use **Next** above the rows to find the fifth joint. Only **#3 → #1 Drum** remains on the page. Visit Flight centre with **F1** and return the same way. The reading should still be **29.530 t**. Moving to the capsule with the part arrow clears the list because the root has no parent.

## A paused measurement

Roll out Spire. Open **Sensors**, select **#7 Towline** and choose **Load paths**. Choose **Record loads**, **Full** and **Stage**, then advance **2.375 s**. At **#5 → #4**, the whole joint carries **105.53 kN**. Choose **Part share** to see Towline’s contribution of **418.47 kN**.

Open **Applied forces**. Click **Control jets**, press **Tab**, then **Enter** to select **Aerodynamics**. The row gives force and moment magnitudes. Read the signed components below it.

![Aerodynamics selected for the whole vehicle at 2.375 seconds](load_access_air.png)

Change the scope without advancing the clock. These are the aerodynamic readings in the replay.

| Scope | Force | Moment |
| --- | ---: | ---: |
| Whole vehicle | 62.46 N | 0.00 N·m |
| #7 Towline | 0.00 N | 0.00 N·m |
| #6 Cask | 11.96 N | 0.00 N·m |

## After release

Return to **Whole vehicle**. Advance another **0.125 s**. The aerodynamic force updates to **70.73 N**. Return to **Joint reactions**, choose **Cut**, then **Stage**. **Separation** shows the impulse through each retained connection in newton-seconds. Select the capsule to read the kick on the entire piece.

![The 346.09 N·s impulse through Kite’s connection after the lower stage separates](load_access_release.png)

## Replay

On base `9aa3feb`, `STRESS.workshop.leaf.0.name` first found an empty button name for the focused Towline row, even though **#7 → #6**, **Towline** and **1.200 t** were visible. The labels for all four connections also remained visible in Godot’s scene tree behind Applied forces.

```sh
python3 tools/check.py --suite load_access --phase-timeout 0 --jobs 1
python3 tools/check.py --suite load_access --phase-timeout 0 --jobs 1 --rendered
python3 tools/check.py --suite load_paths --phase-timeout 0 --jobs 1
python3 tools/check.py --suite load_day --phase-timeout 0 --jobs 1
```

On Linux with Godot 4.7.2, the focused replay passed all 247 headless checks and 262 rendered checks. The three full 1280 × 800 frames above come from the rendered replay. The existing `load_paths` and `load_day` suites passed 308 and 85 headless checks respectively. All 85 `load_day` results matched the clean baseline. Some earlier launches timed out at the engine version query before any game checks ran. The successful retries used the same verifier settings.

The replay sends pointer and keyboard events through the production scene. It checks Godot’s accessibility names against the displayed labels and detached load data. The rendered run also compares the stripe with the adjacent button surface. The snapshot comparisons cover inspection between intentional flight commands.

These checks cover application properties and in-game rendering. Testing announcements with a platform screen reader remains open.

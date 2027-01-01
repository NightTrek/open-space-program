# Read the capture errors before committing burns

Open-Orbit-Task M50-176 · [Issue #499](https://github.com/NightTrek/open-space-program/issues/499)

**Review** opens the planner. Stop there to keep your schedule. **Use** replaces the schedule and **Arm schedule** gives guidance control. Pressing **Space** in Atlas resumes flight and clears the offer.

## Estimate a transfer to Orra

1. Use a fresh Spire on Vela. Choose **Roll out → F3 → H → Guide to orbit** at 150 km and 90°. Leave **Play** off. Set the interval to `420`, click **Advance s** once and wait for **Orbit established** at **00:07:00**. Press **Esc**.
2. Choose **Map M → Open atlas → Transfer → Target / Orra**. Keep capture altitude at 120 km and earliest delay at 0 s. Choose **Find transfer window**.
3. At **2004.74 m/s**, look above **Inspect event**. Capture is pinned at **+124.85 d**. Check the two readings again after closing Atlas with Esc and reopening it.

| [Before](01-before.png) | [After](02-after.png) |
| --- | --- |
| Two positive errors rounded to zero. | **Altitude error <1 mm** and **Speed error <0.001 m/s** |

Both 1280 × 800 X11 captures come from a simulated flight through the controls with Guide and Pause pressed in the same frame. The estimate missed by about 0.00001114 m in altitude and 0.00000000170 m/s in speed. The stored numbers and the paused flight at T+420 s match across builds. Actual zeros still read **0.00 m** and **0.000 m/s**.

## Rehearse with the engines

Choose **Fly rehearsal**. While **Cancel trial** is visible, a single progress line replaces both readings and Review is unavailable. This step may pass quickly.

The direct Orra offer above goes **Off target**. Its amber rows show **Max altitude error 253.14 m** and **Velocity error 0.006 m/s**. The first measures the larger miss at the low or high point of the new orbit. The second includes the difference in direction from a circular orbit at cutoff. Switch to **Orbit**, then back to **Transfer**. The readings should stay the same.

For a second route, repeat the launch and keep **Target / Skein** at 120 km. Choose **Find transfer window → Fly rehearsal**. Check **147.15 m**, **0.010 m/s** and the warning about altitude and velocity. Choose **Review 2 burns**. The clock should still read 420 s and the schedule should be empty.

The [Orra comparison](../event-units/README.md) uses a different 2006.04 m/s route. The [manual Spire launch](../spire-skein/README.md) starts the transfer at T+523.05 s and targets 5 km. Expect different errors on those flights.

## Repeat the checks

Use Godot 4.7.2 from the project root. The second command needs a display.

```sh
python3 -B tools/check.py --suite capture_readout --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite capture_readout --rendered --jobs 1 --phase-timeout 0
```

The [40 checks](../../../tests/astrodynamics/capture_readout.gd) use controlled values, the console’s text drawing code and Godot’s font metrics. The flights and screenshots above come from separate playtests.

AI-assisted implementation, testing and review.

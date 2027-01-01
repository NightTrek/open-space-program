# Check docking collars at a world crossing

[M50-181 · #507](https://github.com/NightTrek/open-space-program/issues/507) · Godot 4.7.2 · 1280 × 800

Plover is still in Vela’s frame when Beacon House enters Skein’s. The vehicles are about 40 m apart. Comparing the two local positions directly put them 6,800 km apart in the collar chooser. The docking instruments already used a common frame.

## Compare the readings

1. At the middle sample in `berthing_frames`, keep the pair paused. Read **Face distance** and **Closure** in Exterior.
2. Open **Ports 2 → 2**. In **Choose docking collars**, compare **Range** and **Closure** with the instruments.
3. Use the arrow on the Target side to preview collar **#6**. Its bottom face points the opposite way. The sign of closure follows that face’s axis.
4. Choose **Close**. The active pair should still be 2 → 2. Previewing a collar should leave time, guidance and both craft unchanged.

![Exterior shows 39.99 m between the two selected collars and a closure of +0.057 m/s](instruments.png)

| Target | Before | With the fix |
| --- | --- | --- |
| #2 · 0° | ![Selected collar gives 6.800 Mm and −515.772 m/s](before.png) | ![Selected collar matches the instruments at 39.99 m and +0.057 m/s](after.png) |
| #6 · 180° | ![Other collar gives 6.800 Mm and +515.772 m/s](alternate-before.png) | ![Other collar gives 45.80 m and −0.057 m/s](alternate-after.png) |

## Repeat the regression

From the repository root, run the headless check and then use a display for the rendered check.

```sh
python3 -B tools/check.py --suite berthing_frames --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite berthing_frames --jobs 1 --phase-timeout 0 --rendered
```

The test sets up a synthetic approach at 24,005.375 s and samples it at offsets of 0, 0.1125 and 0.25 s. Only the middle sample straddles the boundary. The selected face uses the pair’s reading as the reference. The other face uses Skein’s position and velocity at the chaser’s sample time.

Apply only `tests/berthing_frames.gd` and `tests/suites/engineering/berthing_frames.json` to [3c026fd9](https://github.com/NightTrek/open-space-program/commit/3c026fd9568e87085a3e85d86a06d99e0c28af14). In both modes, 49 of 51 checks pass. The first failure is `WORKS.optics.straddling.ports.target2`, followed by `target6`. Add the change in `client/berthing/ports.gd` and repeat. All 51 pass.

These unedited X11 frames come from a separate replay of the same approach with injected pointer input. The exterior view and both same-frame previews matched byte for byte across revisions. This checks a paused preview. It does not assess the final approach controller in [#409](https://github.com/NightTrek/open-space-program/issues/409).

AI assistance was used for the change, tests and capture.

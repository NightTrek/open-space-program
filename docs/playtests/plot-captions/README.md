# Reading the unit beside a future event

M50-70 · [#214](https://github.com/NightTrek/open-space-program/issues/214) · Godot 4.7.2 stable · Linux · 1280 × 800

An apoapsis detail of **+23h 59m · 1000 km** lost the last letter of the unit on the [#135 parent](https://github.com/NightTrek/open-space-program/commit/cf76939ddd6c697baf87a36ef33e388b147aef34). At the enlarged map size, the 12 px captions also looked softer than the surrounding controls.

The chart now measures the formatted line before it places the box. Glyphs use the plot's local enlargement. The existing margins, normal-size lettering and 41 px height remain in place.

| Full 1280 × 800 capture | Parent | Updated |
|---|---|---|
| Five formatter samples at 1× | [Before](normal-before.png) | [After](normal-after.png) |
| Same events at 40/23 | [Before](wide-before.png) | [After](wide-after.png) |
| Pinned crossing at 40/23 | [Before](flight-before.png) | [After](flight-after.png) |

## Reproduce the boundary

1. Use the `plot_captions` suite below. The sample feeds the chart formatter an apoapsis time of 86,399 s and an altitude of 999,999.9 m. The rounded detail measures 122 px. The previous 136 × 41 box left only 119 px after padding.
2. Inspect the last **m** of **km** at the right end of the first caption. Allowing 139 px for the box preserves both margins. The exact 119 px periapsis sample still fits the original 136 px box.
3. Check the enlarged sample, including the lettering of the scale. The fixture uses the [#204 chart](https://github.com/NightTrek/open-space-program/issues/204) enlargement of 1280/736 = 40/23. Only the plot layer expands.
4. The synthetic marker at x=434 is close enough to require a new caption position once the box grows. The test checks the gap to the marker, room for longer readings and separation from the other four events.

The formatting examples deliberately combine extreme values to exercise the available width. The separate flight check creates a capsule 12.72 m above the surface moving upward at 8.2 m/s. It selects the ground crossing with pointer input, changes size twice and compares the actual predictions, marker placement, selected sample, zoom and vehicle state. This branch tests the shared plot directly. It does not install the standalone view or its input routing.

## Observations

The original marker suite passed 46 checks on `cf76939ddd6c697baf87a36ef33e388b147aef34`. With the new test and the original plot, three of 15 headless checks failed. The first was `PROJUI.caption.expand` with a 136 px box where 139 px were needed. Repositioning and the longer samples also failed. Eight of 29 rendered checks failed, adding the clipped 1× detail and all four enlarged text comparisons. The same test passed 15/15 headless and 29/29 rendered after the change.

One more check compares the time selected by the pointer with the predicted ground crossing. Both readings were 2.73981448193842 s. With this check the suite passed 16/16 headless and 30/30 rendered. The five captured images were unchanged.

The rendered checks compare the title, two details and scale against full strings drawn without a width limit at the requested sampling factor. A separate pixel comparison of these PNGs found the following changes.

| Pair | Changed pixels | Where |
|---|---:|---|
| 1× samples | 279 | Right edge of the expanded apoapsis box, x=404–423 and y=130–170 |
| 40/23 samples | 18,304 | Expanded box and its connector, interiors of the other captions, and scale text |
| 40/23 pinned flight | 5,975 | Apoapsis text (2,694), ground crossing text (2,865) and scale text (416) |

The original and updated 1× flight frames were identical, including after returning from the wider view. Counts describe these captures on the stock fallback font and software OpenGL renderer. Other interface scales, fonts and GPUs remain untested.

## Commands

Run from the project root. A display is needed for the final three commands.

```sh
python3 tools/check.py --suite marker_labels --phase-timeout 0 --jobs 1
python3 tools/check.py --suite projection_ui --phase-timeout 0 --jobs 1
python3 tools/check.py --suite plot_captions --phase-timeout 0 --jobs 1
python3 tools/check.py --suite plot_captions --phase-timeout 0 --jobs 1 --rendered
python3 tools/check.py --suite marker_labels --phase-timeout 0 --jobs 1 --rendered
python3 tools/check.py --suite projection_ui --phase-timeout 0 --jobs 1 --rendered
```

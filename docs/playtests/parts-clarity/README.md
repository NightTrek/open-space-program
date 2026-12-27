# Find the selected part

With **All parts** open and the search field empty, press **Ctrl+F** or **Command+F**, then **Down**. A pale blue ring shows which control has keyboard focus. **Enter** selects Wayfinder. A folded gold corner and a stripe stay with it when **Right** moves focus to Swift canopy. The name on the card follows the keyboard or the pointer. Moving the pointer leaves Wayfinder selected.

![The opening parts tray with a vertical-bay vehicle in the studio](clarity_rest.png)

## Follow Wayfinder

| Build | Down | Enter | Right |
|---|---|---|---|
| #194 | ![Gold focus around Wayfinder](parent_before.png) | ![Gold focus and gold selection at the same edge](parent_together.png) | ![Two gold edges around adjacent tiles](parent_apart.png) |
| M50-65 | ![A blue ring around Wayfinder](clarity_before.png) | ![The ring surrounds the gold fold](clarity_together.png) | ![The fold stays on Wayfinder as the ring moves to Swift canopy](clarity_apart.png) |

[View the selected, focused model and its help card at 1280 × 800.](clarity_full.png)

Hover over Wayfinder first without a selection, then after moving focus to Swift canopy. The lighter backing and fine edge identify the hovered part. **Menu** inspects the keyboard target. A right-click inspects the pointer target. Dragging the selected tile supplies its own hardware ID. **Escape** cancels the drag.

With the blue ring on Swift canopy, move the pointer from Wayfinder into the studio without clicking. The card returns to Swift canopy. Press **Enter** to select it and read the placement hint. Moving away after a mouse click or a hover alone hides the card. Starting a drag also hides it.

| Pointer only | Pointer on the choice, keyboard on its neighbour |
|---|---|
| ![Wayfinder hover without a selection](clarity_hover.png) | ![Wayfinder hover with Swift canopy focused](clarity_mixed.png) |

## Navigate the rail

Start in the search field. **Tab** moves to **All parts** and then **Engines**. The stripe and gold icon identify the active category until **Enter** applies the new filter.

| Search | Active category focused | Next category focused |
|---|---|---|
| ![Focused search field](clarity_search.png) | ![All parts active and focused](clarity_active.png) | ![All parts active and Engines focused](clarity_inactive.png) |

An empty vertical bay starts with eight capsules and the aircraft bay starts with seven cockpits. From search, press **Down**, **End** and **Tab** to reach [Browse all 504 parts](clarity_browse.png). **Enter** returns focus to the first item of the full three-column tray.

## Reproduce the samples

Run from the repository root with Godot 4.7.2 stable (`ed1daf0bf`). The last two commands require a display.

```sh
python3 tools/verify.py --suite parts_tray --phase-timeout 0 --jobs 1
python3 tools/check.py --suite parts_clarity --phase-timeout 0 --jobs 1
python3 tools/check.py --suite parts_tray --rendered --phase-timeout 0 --jobs 1
python3 tools/check.py --suite parts_clarity --rendered --phase-timeout 0 --jobs 1
```

The [original tray journey](../parts-tray/) and its images are unchanged. The new journey uses that test's Sandbox scene, studio and real viewport event handlers. It hides the other workshop controls and mounts the tray at (0, 46). The host records choices and supplies a sample placement hint without installing parts or changing the design. The two full images show the 1280 × 800 game window. The comparison images use unscaled regions of the rendered window, starting at (0, 46). The pointer views include the adjacent card.

## What changed in the game pixels

On #194 (`2bf582de30adb229c4bf8b12698c6d1aff5ac4be`), the new opening capture matched [the original PNG](../parts-tray/first.png) byte for byte. All 116 inherited headless checks passed. On that same source the first new failure, `PROGRAM.tray.clarity.raised`, found borders or shadows on all 20 categories and 24 tiles. The second found gold focus styling across 49 controls. Nine pixel checks also failed on the rendered run. Both Wayfinder and Swift canopy showed `#ffce59` at all four edge midpoints after **Right**.

With the visual change, the same 19 headless and 41 rendered checks passed. The gold fold stays inside the two-pixel `#9ff4ff` ring. The measurements below use relative luminance after converting the captured sRGB values to linear light. The test checks the four side midpoints against pixels two places inward. The fold check samples three gold pixels and one background pixel beyond the diagonal.

| Sample | Ink | Backing | Measured contrast |
|---|---|---|---|
| Focus on Wayfinder before and after selection | `#9ff4ff` | `#555e69` | 5.28:1 |
| Focus on the active or inactive category | `#9ff4ff` | `#303845` | 9.49:1 |
| Focus on search | `#9ff4ff` | `#222934` | 11.75:1 |
| Focus on Browse all | `#9ff4ff` | `#536477` | 4.88:1 |
| Selection | `#ffce59` | `#555e69` | 4.46:1 |
| Selection under the pointer | `#ffce59` | `#5f7081` | 3.45:1 |

In the opening frames, the contrast between the tile backing and the tray fell from 1.62:1 to 1.32:1. The Swift landing gear still stands out. In its eight-pixel inset, 734 pixels were at least 0.16 darker than their background, up from 710 on the parent. This uses the original tray test’s `get_luminance()` scale. The studio to the right of the tray was pixel-identical.

After the change, four starts of the inherited `parts_tray` suite stopped at the 15-second Godot version check, three rendered and one headless. Each reported zero assertions. With the same startup limit, the next headless run matched all 116 original case records. The rendered runner then passed all 131 checks. Its opening PNG matched the new journey’s opening PNG byte for byte.

The surrounding shell returned status 1 on the completed rendered run. The runner’s own saved status was 0. Its report contained no errors, all 116 shared case records matched the headless run, and the sizes and SHA-256 digests of all five captures matched the report.

## Limits

The game ran on Linux x86-64 with X11 and software rendering. It used synthetic mouse and keyboard events at viewport level. Physical devices, a screen reader, alternate scaling, other renderers and the complete assembly floor need separate review. The measurements cover these pixels and routes only. Accessibility conformance and hardware performance remain untested.

The changes and playtest were prepared with OpenAI Codex using the existing Open Orbit meshes and engine font. Human visual review is pending.

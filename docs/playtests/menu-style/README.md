# Workshop controls

The [first-launch walkthrough](https://github.com/NightTrek/open-space-program/pull/60) shows how the blue panels, cyan selections and flat buttons looked before this change. The reference for the update is the compact industrial feel of classic Kerbal Space Program menus. The comparison is qualitative. The palette was chosen for Open Orbit and checked in its own scenes. No art, layout, fonts or color samples were imported from another game.

![Workshop with a lime line below Vertical bay, an amber outline around Library and gray catalog rows](workshop.png)

The green **Vertical bay** tab includes an underline. It stays selected while keyboard focus moves to **Library**. In the catalog, selecting a part adds a stripe beside its name. Picking the next part removes the previous stripe. The preview still requires **Attach part** to change the craft.

| Control | Appearance | Player cue |
| --- | --- | --- |
| Frame and button | Graphite `#282c30`, steel `#42494f` | Raised edge and shadow, inset on press |
| Primary action | Yellow-green `#abd26a` | Dark text on Roll out before a part preview |
| Selection | Dark green `#344d2e`, lime `#bcf181` | Underline on the active bay and stripe on the chosen part |
| Keyboard focus | Amber `#ffcb62` on dark controls | Two-pixel outline, dark outline on bright buttons |

The top navigation and instrument markers keep their own accent colors. This change styles the common controls and the workshop. It preserves tab order, button positions, shortcuts and flight behavior.

## Check the interaction

Start with Spire on the stand. **Roll out** should have a raised edge and a shadow. Check the hover and pressed states, then move focus to **Save**. The header in the screenshot gives it a raised face. The [Flight centre revision](https://github.com/NightTrek/open-space-program/pull/108) groups **Save all** with **Restore** on the navigation bar. Look for an amber outline as keyboard focus moves between those commands.

The test measures the workshop action against the panel and checks Save separately over the actual header background. It accounts for text and outline opacity before measuring contrast. Text must reach 4.5:1. The primary button surface and focus outline must each reach 3:1.

Run the following from the repository root. The second command needs a display.

```sh
python3 tools/check.py --suite menu_style --phase-timeout 0
python3 tools/check.py --suite menu_style --rendered --phase-timeout 0
```

The test opens the real workshop, focuses Library, presses Enter, checks Close, then presses Escape. The snapshot must be unchanged. It selects two parts in succession and switches bays. Inspect the workshop, library and selection captures. The checks calculate contrast from the sRGB theme colors for Library, Save, Category and Adjust at rest, on hover, pressed and disabled. They do not measure text over every scene or certify the whole interface.

## Docking picker

The shared primary button also appears in the docking collar picker. On the first pass, the right instrument band in that scene had 38 bright samples at 1280 × 800. The existing rendered check requires more than 38. The lighter primary surface with dark text produced 230 bright samples at the same size. The test and thresholds are unchanged. The menu suite also checks at least 3:1 contrast for the primary surface against the panel at rest, on hover and while pressed.

Run `python3 tools/check.py --suite berthing_ui --rendered --phase-timeout 0` on a display that lets the game open at its native 1280 × 800. Check the right side of the **Use these collars** button in the port picker capture.

## Combined view

The images here are original Godot 4.7.2 captures on Linux at 1180 × 737 using software rendering. They include [the flight centre](https://github.com/NightTrek/open-space-program/pull/84) at `31fbe8de` and [the new design library](https://github.com/NightTrek/open-space-program/pull/86) at `b57ae14a`. Individual branches may show different navigation or library content. To reproduce the two Spire choices on the combined tree, run the rendered `library_menu` suite as well.

![Library with the filed Spire in the numbered list and the example beneath it](library.png)

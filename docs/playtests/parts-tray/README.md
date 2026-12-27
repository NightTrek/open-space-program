# Browse assembly hardware

The tray shows up to 24 parts at a time. The first page mixes rocket and aircraft hardware. The vertical strip filters by category. Hover over a symbol or focus it to read the category name. A stripe marks the active category and its name appears above the grid.

![An open catalog with 24 hardware previews in three columns beside the vehicle.](first.png)

## Find and choose a part

- Press **Ctrl+F** or **Command+F** to search by name, category, propellant or catalog ID. **Down** moves to the first match. If nothing matches, **Show all parts** clears both filters.
- Use the wheel over a tile to scroll by one row. The footer arrows and **Page Up** or **Page Down** move by one page. **Home** and **End** reach the first and last matches.
- Hover over a tile or focus it with the arrow keys to read the name, dry mass, size and capability. Right-click, **Menu** or **Shift+F10** requests the full specification.
- Choose a part with a click, **Enter** or **Space**. Drag from a tile to begin placement. **Escape** cancels the drag.

![Keyboard focus on Swift canopy after searching for swift.](search.png)

![Hovering over Daybreak in the Power category reveals its generation rating.](power.png)

## Assembly floor contract

Mount `client/sandbox/parts_tray/tray.gd` at (0, 46) on the 1280 × 800 floor. It occupies 270 × 692 pixels. Leave its parent unclipped so the passive description can appear beside the grid.

| Member | Responsibility |
|---|---|
| `choose(part_id: String)` | Reports an explicit choice by stable catalog ID. The host owns placement. |
| `inspect_part(part_id: String)` | Requests details without changing selection or attaching hardware. |
| `set_part(part_id: String)` | Mirrors the host selection without emitting another choice. An empty ID clears it. |
| `focus_search()` | Focuses the filter and selects the current query. |
| `{"source": "hardware", "part_id": id}` | Supplies the studio's existing drag payload. The drop target owns validation. |

The host owns drafts and saves. The tray reads the live catalog and renders the studio's hardware meshes together in one orthographic viewport. It refreshes when the visible list changes.

## Reproduce the captures

Use Godot 4.7.2 from the repository root. The second command requires a display.

```sh
python3 tools/check.py --suite parts_tray --phase-timeout 0 --jobs 1
python3 tools/check.py --suite parts_tray --rendered --phase-timeout 0 --jobs 1
```

The fixture mounts the tray as the Sandbox scene opens, hides the existing editing controls and retains the real vehicle and studio. The checks compare every browsable ID with the catalog, exercise input and accessibility properties, and verify that browsing leaves the workshop and saved files unchanged. No physical screen reader was used.

The registered captures exercise three different routes.

| Capture | Reproduction |
|---|---|
| `tray_first.png` | Open the tray with the pointer over the studio. |
| `tray_search.png` | Search for `swift` and press **Down**. |
| `tray_power.png` | Clear the search, choose **Power** and hover over **Daybreak**. |

Each visible model must project into its own tile. The rendered checks also inspect the interior of every visible tile for highlights, shadows and enough painted pixels to rule out a blank square or a tiny dot.

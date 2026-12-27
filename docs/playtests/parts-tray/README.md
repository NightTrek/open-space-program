# Browse assembly hardware

## Start an empty design

In a blank vertical bay, **Capsules** shows eight choices with Wayfinder first. In a blank aircraft bay, **Cockpits** shows seven choices with Swift canopy first. Hover over a tile or focus it to compare sizes, masses and seat counts.

![Wayfinder and seven more capsules beside an empty vertical stand.](capsules.png)

![Swift canopy and six other cockpits in the aircraft bay.](cockpits.png)

Any part can come first. Select **Browse all 504 parts**, use the category strip or type in the search box. From the keyboard, press **Down** in search to enter the grid, **End** for the last suggestion and **Tab** for **Browse all 504 parts**. **Enter** opens the full grid and focuses its first tile.

Choosing a suggestion leaves the short page open during placement. Installing the first part opens the full grid. If you already switched to another page, category or search, that view stays in place.

## Browse the catalogue

The full tray shows up to 24 parts at a time. Its first page mixes rocket and aircraft hardware. The vertical strip filters by category. Hover over a symbol or focus it to read the category name. A stripe marks the active category and its name appears above the grid.

![An open catalog with 24 hardware previews in three columns beside the vehicle.](first.png)

## Find and choose a part

- Press **Ctrl+F** or **Command+F** to search by name, category, propellant or catalog ID. **Down** moves to the first match. If nothing matches, **Show all parts** clears both filters.
- Use the wheel over a tile to scroll by one row. The footer arrows and **Page Up** or **Page Down** move by one page. **Home** and **End** reach the first and last matches.
- Hover over a tile or focus it with the arrow keys to read the name, dry mass, size and capability. Right-click, **Menu** or **Shift+F10** requests the full specification.
- Choose a part with a click, **Enter** or **Space**. While the floor previews it, hover over the selected tile or focus it to read the next step. For example, Wayfinder in an empty bay shows **Place first part · Esc to cancel**. Other tiles still show how to choose them.
- Drag from a tile to begin placement. **Escape** cancels the drag.

![Keyboard focus on Swift canopy after searching for swift.](search.png)

![Hovering over Daybreak in the Power category reveals its generation rating.](power.png)

## Assembly floor contract

Mount `client/sandbox/parts_tray/tray.gd` at (0, 46) on the 1280 × 800 floor. It occupies 270 × 692 pixels. Leave its parent unclipped so the passive description can appear beside the grid.

| Member | Responsibility |
|---|---|
| `choose(part_id: String)` | Reports an explicit choice by stable catalog ID. The host owns placement. |
| `inspect_part(part_id: String)` | Requests details without changing selection or attaching hardware. |
| `set_part(part_id: String, hint: String = "")` | Mirrors the host selection without emitting another choice. The optional plain-text instruction updates the selected tile's open card and accessible description. Omit it for the usual browsing help. An empty ID clears the selection. |
| `reset_filters(starting_bay := "")` | Clears both filters on a design switch. Pass `"vertical"` or `"horizontal"` for an empty stand. Call with no argument for the ordinary first page. Preserves selection and focus unless the focused control disappears, in which case the first tile takes focus. |
| `finish_start()` | Call when the first part has been installed. Restores the normal order only if the short page is still showing. Focus follows the same part on the full first page when available. |
| `focus_search()` | Focuses the filter and selects the current query. |
| `{"source": "hardware", "part_id": id}` | Supplies the studio's existing drag payload. The drop target owns validation. |

The host owns drafts and saves. Pass the current placement action and the cancel key to `set_part` whenever the preview changes, even if the part ID stays the same. For a blocked preview, use **Check placement · Esc to cancel** and keep the reason visible on the floor. Call `reset_filters()` when changing designs so a search from the previous design cannot hide the first part.

The tray reads the live catalog and renders the studio's hardware meshes together in one orthographic viewport. It refreshes when the visible list changes. On a short page, `results` still contains every part exactly once. The visible choices come first by catalog shape. The wheel stays on that page and keyboard navigation stops at its last tile. Search and category changes, including **All parts**, immediately restore ordinary browsing.

## Reproduce the captures

Use Godot 4.7.2 from the repository root. The second command requires a display.

```sh
python3 tools/check.py --suite parts_tray --phase-timeout 0 --jobs 1
python3 tools/check.py --suite parts_tray --rendered --phase-timeout 0 --jobs 1
```

The fixture mounts the tray as the Sandbox scene opens, hides the existing editing controls and retains the real vehicle and studio. For the two starter captures, it gives the studio an empty display in the requested bay without replacing the live design. The checks compare every browsable ID with the catalog, exercise input and accessibility properties, and verify that browsing leaves the workshop and saved files unchanged. No physical screen reader was used.

After the first three captures, the fixture supplies placement instructions directly to the tray. It changes the hint on Wayfinder with the card open, then checks that switching or clearing the selection restores the browsing help. It also searches for `engine` in **Engines**, advances one page and resets the filters. **All parts** should reopen on page one with Wayfinder selected and keyboard focus still on **Engines**.

The registered captures exercise five different routes.

| Capture | Reproduction |
|---|---|
| `tray_first.png` | Open the tray with the pointer over the studio. |
| `tray_search.png` | Search for `swift` and press **Down**. |
| `tray_power.png` | Clear the search, choose **Power** and hover over **Daybreak**. |
| `tray_capsules.png` | Start a blank vertical design and hover over **Wayfinder**. |
| `tray_cockpits.png` | Start a blank aircraft design and hover over **Swift canopy**. |

Each visible model must project into its own tile. The rendered checks also inspect the interior of every visible tile for highlights, shadows and enough painted pixels to rule out a blank square or a tiny dot.

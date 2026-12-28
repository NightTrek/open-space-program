# Follow a transfer to Orra

Open **Inspect event** and let go without moving. The list should stay open. Pick a burn and the closed menu should show the same event as the pin. Fit the map or return to the same forecast and the name should stay in place.

![Capture at Orra selected at +124.85 days. The closed menu at lower right names the burn.](after_capture.png)

## Try it from a fresh workshop

1. With **Spire** on **Vela**, choose **Roll out**. Press **F3**, then **H** for Departure. Leave the height at 150 km and the bearing at 90°. Choose **Guide to orbit**. Look for **Vertical departure** and **Paused**.
2. Select the interval field beside Play. Replace the initial `1` with `420` and choose **Advance s** once. Wait for **Orbit established** at T+00:07:00.00. Press Escape.
3. Choose **Map**, **Open atlas** and **Transfer**. Change the target from Skein to Orra. Leave the capture altitude at 120 km and the earliest delay at 0 s. Choose **Find transfer window**.
4. Press the centre of **Inspect event / 13**. Wait half a second after the list opens. Release without moving. Check the arrival pin still reads **+124.85 d**. Press Escape to close the list.
5. Tab to **Inspect event**. Press Enter, move to **Depart** with the arrows and press Enter again. Press **F** to fit, then Escape and reopen Atlas. Try **Correct** and **Capture**.

### Opening the list

| One stationary press and release | With the button held | After release |
| --- | --- | --- |
| Original | [Encounter covers the opener](before_open.png) | [The pin moves to +123.21 d](before_release.png) |
| Revised | [List above the button](after_open.png) | [Still open at +124.85 d](after_open.png) |

Both runs used one X11 pointer press at (1095, 648) in the 1280 × 800 game. The driver waited for the open frame and another 450 ms before releasing at the same pixel. Total press times were 2.43 s and 3.06 s, including the time to draw and save the frame. The fourth draw after release is shown. On the revision the open and released frames were byte-for-byte identical. The original committed row 8. The revised menu emitted no choice.

### Choosing a burn

| Choice | Delay | Before | After |
| --- | ---: | --- | --- |
| Depart from Vela | +22.50 d | [Prompt](before_depart.png) | [Depart selected](after_depart.png) |
| Correct course | +74.75 d | [Prompt](before_correct.png) | [Correct selected](after_correct.png) |
| Capture at Orra | +124.85 d | [Prompt](before_capture.png) | [Capture selected](after_capture.png) |

The menu follows the exact event. Enter `10786738` in **Delay · s**. This pin still reads +124.85 d but sits over nine seconds beyond the proposed Capture. The menu returns to **Inspect event / 13**. **Now** also clears the selection.

## Reproduce the automated comparison

The registered test uses a fresh Spire and sends Guide and Pause before the first flight tick. The manual route above uses the paused Departure page to reach the same 150 km parking orbit. Both start the search at tick 50,400. These views show an impulse estimate. The vehicle stays at Vela and the maneuver queue stays empty.

Run on Godot 4.7.2 with a display for the second command.

```sh
python3 -B tools/check.py --suite atlas_selection --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite atlas_selection --phase-timeout 0 --jobs 1 --rendered --report atlas-selection.json
```

For the original behavior, run those commands on `2259b18cf4a554e219949e27392992df150b78bd` with only [the test](../../../tests/astrodynamics/atlas_selection.gd) and [its registration](../../../tests/suites/astrodynamics/atlas_selection.json) added. The first failure is `ATLAS_DAY.selection.depart.selected`. The original selected row is 0 even though the pin moved to the departure time at row 3.

| Build | Headless | Rendered |
| --- | ---: | ---: |
| Original with the same test | 131/147 | 143/159 |
| Revised | 147/147 | 159/159 |

Ten failures covered the selected row and caption after the three choices, Fit and re-entry. In these runs the original also failed six checks on opening, releasing and dismissing the list. The exact result of releasing over a row depends on the duration. The geometry check on press is independent of timing.

The six closed-menu images are unmodified captures from the registered test. All changed pixels in each pair are inside the menu button. The three opening images come from the separate X11 check above. Neither test sends a flight command from Atlas.

M50-103 · [#309](https://github.com/NightTrek/open-space-program/issues/309) · AI-assisted by Rowan Vale (Codex).

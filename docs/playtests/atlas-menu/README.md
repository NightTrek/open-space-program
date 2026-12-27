# Inspect an orbit without moving the flight clock

Start with a fresh sandbox and **Spire** in the vertical bay. Use a disposable profile. The screenshots show a 1280 × 800 window.

1. Choose **Roll out**, press **M** and choose **Open atlas**. On the pad, the period is undefined. Check for a dash and an explanation. Press **Esc**, then **M** to return to the rocket.
2. Leave the target at 150 km. Choose **Guide to orbit**, then **Pause** immediately. Enter `420` seconds and choose **Advance**. Wait for **Orbit established**. The automated flight pauses before the first tick. A manual run can differ by the time between clicks.
3. Press **M**, choose **Open atlas** and press **F** to fit. On the [Orbit page](atlas_menu_orbit.png), look for underlines under **Local orbit** and **Orbit**. Both apsides should be near 150 km. **NOW** identifies the inspection point. **Live flight** should say **Paused**.
4. Hover over the coast path. During the [preview](atlas_menu_preview.png), **Advance to pin** stays disabled. Press **N** to draft a burn at the preview time. Check the **Epoch** and leave via **‹ Flight** without adding a burn. Reopen the atlas and hover again. Moving to **Plan burn now** clears the preview. Clicking it should give the current epoch instead.
5. Return via **‹ Flight** and reopen the atlas. Select **Span**, type `5` and press **Esc** to cancel the edit. Set **Delay** to `123` and press **Enter**. Check **PIN**. Leave **Advance to pin** alone. Move over the path and click **Plan burn at pin**. A flight paused at 420 s should give an epoch of 543 s. Leave the draft and reopen the atlas.
6. Click **Orbit** and press **Tab** until **Show orbital elements** has focus. Press **Enter**. Check the [expanded readings](atlas_menu_details.png), including six decimal places for eccentricity. Tab to **Inspect event**, then press **Shift+Tab** to return. Toggle the readings by key and by click. The pin and clock should remain unchanged.
7. Try **Edge**, **Plane** and **3D**. Move the pointer away and check keyboard focus with **Tab** and **Shift+Tab**. Choose **Vela system**, then **F**. Open **Target** and **Transfer**. Orbit details should disappear. Leave **Skein** selected with capture altitude 120 km and earliest delay 0 s. Choose **Find transfer window**. The [transfer estimate](atlas_menu_transfer.png) pins the proposed arrival. The flight stays paused and the burns are still a preview.

Outside a field, **Esc** returns to the map and **Space** plays or pauses the live flight. Use **Enter** for the focused disclosure.

For the complete trip, see [Fly to Skein and back](../../16-atlas.md).

## Reproduce the checks

```sh
python3 tools/check.py --suite atlas_menu --phase-timeout 0
python3 tools/check.py --suite atlas_menu --rendered --phase-timeout 0
python3 tools/check.py --suite atlas_day --phase-timeout 0
```

The [focused test](../../../tests/astrodynamics/atlas_menu.gd) uses the sandbox’s own controls and compares the flight, burn plan and inspection point across menu actions. It sends Play and Pause within one frame. Synthetic controller A presses exercise the focused disclosure, a temporary `ui_accept` binding and the hidden and unfocused states. Physical controller and assistive technology testing remain open.

## Results on Godot 4.7.2

The first run passed 23 of 46 checks. The first failure was `ATLAS_DAY.menu.initial_frame`. The first rendered run passed 61 of 62 checks. Neither synthetic A press activated the focused disclosure. Adding the ground and hover cases then exposed a missing explanation on the pad and an ambiguous **Plan burn** action during preview.

All 90 headless and 106 rendered checks passed in the final run. The four 1280 × 800 captures show the same flight at 420 s. The 163 checks in the unchanged `atlas_day` journey matched the baseline.

| View | Observation |
| --- | --- |
| Orbit | Apoapsis reads 150.01 km and periapsis 149.97 km. The time marker sits at zero. |
| Preview | The path is 643.4961 s ahead. **N** opens a draft at 1063.4961 s. Moving off the path and clicking **Plan burn now** opens one at 420 s. |
| Expanded | The pin remains 123 s ahead. The focused button reads **Hide orbital elements**. The table shows eccentricity 0.000010 and explains the dash beside Ascending node. |
| Transfer | **120** stays readable while selected. The capture time is 9434.03 s. The mission clock still reads 00:07:00. |

The transfer plot has a crowded area near Skein. The encounter label covers the moon’s centre at this scale. Select the separate **Skein** label or choose **Skein** and **Focus** to centre it. **Depart** and a periapsis share a pixel on the ruler. Use **Inspect event** to distinguish them.

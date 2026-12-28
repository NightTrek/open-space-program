# Fly from a fitted orbit to Orra’s transfer planner

In the compact orbit map, open **Help**. With **Done** outlined, press
**Tab** or **D-pad Down** to reach **All worlds**. Activate it to see the
planets. Move down once or press Tab again to reach **Orra**. Activate it
to open the transfer planner. **Back to flight** returns to the same map.

![Spire at Vela with Orra outlined on the orange orbit. The AP pin is still selected at the 10 Gm scale.](orra.png)

Vela follows the blue orbit. Orra follows the orange one. The white
arrow marks Spire. These are planetary orbits. A path to Orra has yet to be
calculated. The map keeps its AP pin. Atlas starts at **Now**. Opening
Transfer alone leaves the flight plan unchanged. **Plan burn now** opens
the planner for a single burn. To look for a departure to Orra, choose
**Find transfer window**.

## Follow the outline

Start a fresh Spire, choose **Roll out** and **Guide to 150 km**, then pause in
orbit near **T+00:07:00**. Press **M** to open the compact inertial map.
Begin at Fit with no button focused. If a flight button has focus, press
**Esc** to clear it. Only activate a control once you see its outline.

| Step | Keyboard | Controller |
| --- | --- | --- |
| Pin the high point | Tab to **AP**, Enter, then Esc to release focus | Down twice, Right, A, then B |
| Open Help | Tab to **Help**, Enter | Down four times, Up, then A |
| Frame the planets | From **Done**, Tab, Enter | From **Done**, Down, A |
| Open Orra in Transfer | From **Vela system**, Tab, Enter | From **Vela system**, Down, A |
| Return to the map | Esc or a fresh Enter on **Back to flight** | A or B on **Back to flight** |

Selecting **All worlds** changes the camera button to **Vela system**.
Selecting **Orra** opens Atlas with that destination already selected.
If you entered from a focused world link, look for the amber outline at
the upper right. The controller return applies while **Back to flight**
has focus.

## Preview a transfer without changing your flight

For this check, start with an empty plan and no transfer estimate.
Once **Back to flight** is outlined, Tab to **Find transfer window**.
Keep the 120 km capture altitude and zero earliest delay. Press Enter.
Amber marks the proposed path. The cyan curve shows the coast.
The forecast opens at **Capture**.

1. Tab to **Show seconds** and press Enter. The three times on the right
   count from mission start. The **PIN** below the map counts from now.
   In [the arrival view](capture.png), Orra is at the selected end of the
   path, 124.85 days ahead.
2. Tab to **Inspect event**, press Enter and choose **Depart**. In
   [the departure view](depart.png), the pin is at Vela, 22.50 days ahead.
   Check the **PIN** line for the selected time. The event picker may
   show its event count again. The live clock stays at **00:07:00**.
   The unrounded burn times put capture 102.34 days after departure.
3. Press Esc to return to the compact map. The AP pin is still there.
   Use **Open atlas** to revisit the estimate at Depart. The Orra link
   is hidden while the estimate is open.

This example uses the same Spire orbit as the checks below. The two
images come from a separate keyboard run in the game. It stopped before
**Review 3 burns**. No transfer was scheduled, flown or saved.

## Check the map controls

### Change the frame with a key held

Try this separately with Spire paused on the pad at stage 0. Press **M**.
Tab to **Help** and press Enter. From **Done**, Tab to **All worlds**. Hold
**C** to change to Ground track. **All worlds** disappears. Check for the
outline on **Done** before continuing. With no focus, Enter or Space can
change the stage or clock.

While C is still down, press **Enter**, then release C and Enter. Help
should close once. Repeat from a fresh pad with **Space** instead of Enter.
In both cases the clock should read zero and the same stage should be ready.

### Read an event with Help open

At Fit in orbit, with no pin, open Help. Drag the sky until the right
arc is near the right edge. At 1280 × 800, drag from (400, 200) to
(755, 200). Hover **AP** or Tab to it. The reading can move to the top
left. **All worlds** stays below it. Move the pointer off AP to end the
hover. To clear keyboard focus, press **Esc** with the pointer off AP.
The camera control should stay in the same place.

![The top-left reading shows apoapsis in 7m 25s at 150.01 km. All worlds remains visible directly underneath.](hover.png)

## Compare the same view

Open each image at its original 1280 × 800 size. Check the outline and the
last line of Help. Opening Help temporarily replaces some forecast details.

| Moment | Earlier | Revised |
| --- | --- | --- |
| Open Help at Fit | [Done has focus](before_open.png) | [A new direction below the ruler](after_open.png) |
| Press Tab from Done | [Open atlas at lower right](before_tab.png) | [All worlds below the clock](after_tab.png) |
| Open Orra from the wide map | [No initial focus](before_transfer.png) | [Back to flight has focus](after_transfer.png) |

For the Transfer pair, both builds used the existing wheel route. Click
**AP**, scroll out twelve steps at the centre of the plot, Tab to **All
worlds** and press Enter. Press Esc to release focus. Tab to **Orra** and
press Enter. On separate visits, try B, A and Esc. Only Esc returned on the
earlier build. The revised view accepts any of the three from this point.

[After returning to the map](return.png), Spire is still paused at seven
minutes. The selected high point is **7m 25s ahead**. The **49m 29s** value
is the forecast length. Neither value is a transfer time. Zooming back in
with the wheel preserves the pin. Fit resets it.

## Repeat the checks

Use Godot 4.7.2 from the repository root. The second command needs a display.

```sh
python3 -B tools/check.py --suite world_keys --jobs 1 --phase-timeout 0 --report reports/keys.json
python3 -B tools/check.py --suite world_keys --rendered --jobs 1 --phase-timeout 0 --report reports/keys-native.json
```

The [fixture](../../../tests/sandbox/world_keys.gd) uses the production
startup scene and a separate save name. It advances guided Spire to exactly
420 seconds, tick 50,400. Spire is at 150.00 km with zero thrust. The map
steps use Godot viewport events. The input check compares the camera,
selected AP, workshop snapshot, burn queue, stage and paused clock across
the visit. A second Enter down before release must leave Transfer open.
Two deliberate taps may open and close it in one frame.

The matched comparison uses
[`9688e55e`](https://github.com/NightTrek/open-space-program/tree/9688e55e6b42fe8f99afdd37860d688924b3e317)
as its base. Both versions include the input handling from
[#295](https://github.com/NightTrek/open-space-program/pull/295).
For the failing control, copy the fixture and its
[suite registration](../../../tests/suites/sandbox/world_keys.json)
into a separate checkout of that revision. At Fit on the earlier build,
Tab from **Done** goes straight to **Open atlas**. Use the wheel route
above to reach Orra.

The test captures keyboard focus on the local and system maps, the
controller visit to Transfer and the keyboard return. An independent
comparison captured both Transfer images using the same wheel route.
The hover image uses the drag above on the revised map.
All captures use Linux X11 and Mesa llvmpipe. A separate keyboard check
sent 19 key presses and releases through X11 for each return route.
Both Enter and Esc returned once at tick 50,400. Controller events were
injected in Godot. Hardware and spoken output need separate testing.

# Spot keyboard focus on a pinned apoapsis

Open-Orbit-Task M50-169 · [Issue #481](https://github.com/NightTrek/open-space-program/issues/481)

Amber marks the pinned event. The white ring shows where Enter goes. A dark outer edge keeps the ring visible against the bright sky.

## Try it in flight

1. **Roll out** stock Spire. Press **Z** for full throttle, then **Enter** to stage. Press **Space** to run at 1× and again near T+2 s to pause.
2. Press **M**. Leave the pointer over empty sky. Tab until **AP** has focus, then press **Enter** to pin it. Compare [original ascent](before.png) with [the new outline](after.png) at full size.
3. Press D-pad Up to move focus to **Pause**, then controller **B** to clear focus. [AP stays amber](released.png). The clock stays paused.
4. Press **C** and repeat the selection on [Ground track](ground.png).

The AI-assisted replay used simulated controller inputs in Godot’s viewport and advanced directly to tick 240. These 1280 × 800 captures show apoapsis at +0.9 s and 16.30 m. Manual timing can vary.

## Check the rendered edges

Run from the project root with Godot 4.7.2. The second command needs a display.

```sh
python3 tools/check.py --suite map_events --jobs 1 --phase-timeout 0
python3 tools/check.py --suite map_events --jobs 1 --phase-timeout 0 --rendered
```

The separate [chart test](../../../tests/projection/map_events.gd) holds the pin, camera and button rectangle steady. It samples the middle 16 columns at the top and bottom. Within six pixels outside each edge, two consecutive pixels must each reach 3 to 1 contrast against their own unfocused values.

With the new checks against `6ffbb5db`, only `PROJUI.events.focus.ascent.bands` failed, returning `[0, 0]` instead of `[16, 16]`. All 86 headless checks and 98 rendered checks now pass.

In a separate full-map replay, we compared AP with and without focus, both before and after pinning it. We checked 108 straight-edge positions per pair on Inertial and Ground track. The band reached 3∶1 at all 432 positions. The four frames without focus matched the original build byte for byte. We excluded rounded corners.

To inspect one pair here, compare [the focused pin](after.png) with [AP still pinned after focus clears](released.png). On Ground track the outline crosses the edge of the amber marker beside the ship. The white arrow and AP reading remain visible.

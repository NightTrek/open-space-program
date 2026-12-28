# Inspect a flight and plan a burn

[Download the 24-second walkthrough](Open-Orbit-Map.mp4?raw=true) · [English captions](Open-Orbit-Map.srt?raw=true) · [What a draft can change](../../proposals/map-burn.md)

Press **M** in flight. The top strip keeps the flight clock and the vehicle’s live readings. The strip under the plot describes the point you are inspecting. **Now** follows the vehicle. **Preview** follows the pointer. **Pinned** stays on the selected point when the pointer leaves.

![Spire with apoapsis pinned and the Plan burn action next to the marker](pinned.png)

## Try it with Spire

1. Start the standalone sandbox and fly the stock rocket. Choose **Guide to 150 km**. Wait for **Orbit established**, then pause and press **M**. To get there faster, pause during ascent and use **Advance** in the **F3** panel. The recorded run started paused at tick zero and advanced 366 seconds.
2. Select **AP** for the high point or **PE** for the low point. Aim at the dot or its label. You can also click the path or scrub the time ruler. At Spire’s first AP in this example, the pin is about 499.91 seconds ahead of T+366. The live vehicle remains at its original position.
3. Select **Plan burn**. The [draft](draft.png) starts at the solved flight time of about T+865.91 s. The three velocity changes start at zero. The action opens an edit without adding, arming or executing a burn.
4. Return to the map, zoom with the wheel and drag to pan. **Find ship** centres the vehicle and preserves both zoom and pin. **Clear pin** removes the selection and preserves the camera. **Fit** restores the complete path. **C** changes between the orbital frame and the [ground track](track.png), resetting the view and pin.
5. While paused, open **Help** for the controls, then choose **Done** to put it away. Use **Tab** or the D-pad to move focus. **Enter** or controller **A** selects. From the draft opened by this map action, **B** returns when an editor or popup does not own the input. On the map, **B** clears button focus.

A burn action appears by the pin if there is room without obscuring a trajectory or marker. Look in the lower strip if the point is crowded or outside the view. Pause and pin again if time has advanced. A positive offset shorter than a tenth of a second reads **<0.1 s**. Exactly zero cannot open a future draft. [Burn planner safeguards](../map-burn/README.md) also protect unfinished edits.

## Compare the same flight

The first column uses [the compact flight host after #273](https://github.com/NightTrek/open-space-program/commit/7b6d3d3be04a0745dad42bf2ffce30d0340864c9). Open any screenshot at its native 1280 × 800 size.

| State | Previous map | Inspector |
| --- | --- | --- |
| Pad · tick 0 | [![Pad with the previous chart](before-ground.png)](before-ground.png) | [![Pad with ground support and a quiet control strip](after-ground.png)](after-ground.png) |
| Guided ascent · T+60 | [![Previous powered coast estimate](before-ascent.png)](before-ascent.png) | [![Ascent with an AP marker and a labelled ground crossing](after-ascent.png)](after-ascent.png) |
| Orbit · T+366 | [![Prior fixed high and low labels](before-orbit.png)](before-orbit.png) | [![Closed orbit with selectable AP and PE](after-orbit.png)](after-orbit.png) |

During ascent, **If cut now** describes a coast without further thrust or drag. A ground crossing on that path does not predict the result of continued powered flight. [Inspecting a future point under guidance](powered-pin.png) leaves planning unavailable. The flight stays under guidance.

The two runs used the production scene and scripted control input. Their complete flight snapshots agreed on the pad, at ascent tick 7,200 and at orbit tick 43,920. The exterior pad and final coasting frames were also byte-identical between builds. The video uses a fresh save of the same orbit, reloaded through the sandbox. Its first five seconds show the earlier map. A pointer overlay shows clicks.

## Reproduce the checks

Use Godot 4.7.2. Run these commands again with `--rendered` on a display. The inspector suite also exercises interrupted presses, controller focus, a changing clock, switching to the flight panel and restoring the Atlas button.

```sh
python3 -B tools/check.py --suite orbit_overview --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite map_events --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite map_burn --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite orbital_view --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite map_exit --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite flight_view --phase-timeout 0 --jobs 1
```

# Compact flight controls and pilot handoff

Open-Orbit-Task M50-160

[Issue #445](https://github.com/NightTrek/open-space-program/issues/445) · [Working scope](https://github.com/NightTrek/open-space-program/issues/29#issuecomment-8225641273) · [Base 894b138a](https://github.com/NightTrek/open-space-program/commit/894b138a9124a7fb35e71a6967d8db21fc042654)

Full can leave the throttle at 100% and still cancel ascent guidance. These captures show what a player sees before choosing an action. Each image is an unedited Godot frame at 1280 × 800 on Linux with Godot 4.7.2 stable, build `ed1daf0bf`.

## Reproduce the comparison

1. Roll out stock Spire. Start Guide to 150 km and pause. Use F3 to advance to T+1 s, then return to the exterior. The captures use a pause before the first tick and one second of Advance. Check for 100% throttle, active ascent guidance and Stage 01.
2. Move the pointer to the centre of Full. Let the hint open. Move away to dismiss it, then repeat on Stage. Do not press either button.
3. Press M. Hover over Cut. The view should keep the flight controls and propulsion readout visible.
4. Move off Cut, press X once, then return to the exterior with M. The paused flight should still be at T+1 s, now under manual control with zero throttle. Hover over Full again.

| Control | Before | Proposed |
| --- | --- | --- |
| Full during Guide | [Full without the guidance warning](full-before.png) | [Full explains the change to manual control](full-after.png) |
| Stage 01 | [One line reaches into the gauge](stage-before.png) | [Hardware, shortcut, guidance and solid motors](stage-after.png) |
| Cut on the map | [Hint across the readout](cut-before.png) | [Warning below the controls](cut-after.png) |
| Full after Cut | [Manual hint covers the button row](manual-before.png) | [Manual hint clear of the buttons](manual-after.png) |

The original popups covered parts of 11 button rectangles across these four observations. In the proposed views all 63 measured control rectangles were clear. With the pointer away, the matching frames were byte-identical. Checking the button centres after dismissal issued no commands. The one deliberate Cut preserved the active vehicle, clock, tick, stage, fuel and schedule.

## Check input and changing ownership

Run from the project root. The rendered check needs a display.

```sh
python3 -B tools/check.py --suite flight_view --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite flight_view --rendered --phase-timeout 0 --jobs 1
python3 -B tools/dev.py self-test
```

- In a separate run, Tab to Full at T+1 s and press Enter once. Expect one throttle request, manual control and no change to full throttle. Check that the cancellation warning clears. The registered check focuses Full directly and compares the flight at tick 120. A separate 12-step Tab replay reached the same button with the pointer parked away. Enter and simulated controller A each sent one throttle request. Focus alone shows a ring without opening the tooltip.
- Repeat at T+1 s and leave the pointer over Full while the hint is open. The rendered test sends the separate manual takeover command. This cuts the throttle. The current hint should keep its identity, drop the warning and shrink to the same size as a freshly opened hint. Check `PROGRAM.view.takeover.shorten` and `PROGRAM.view.takeover.natural`. On this build the hint went from 240 × 90 to 124 × 40 pixels.
- In orbit, arm a maneuver 120 s ahead. Check the exterior Full and Cut hints, and Cut on the map. Take manual control, leave the maneuver in the queue and return to the map. The test rearms the maneuver while the pointer stays on Cut. Check that the original popup updates on its own. One click should return to manual control without spending fuel, changing the tick or removing the pending maneuver.
- The rendered checks include `PROGRAM.view.takeover.geometry`, `PROGRAM.view.orders.map_refresh` and `PROGRAM.view.orders.map_geometry`. The standard suite checks the live popup. The eight images above come from a separate capture of the same controls and are available for visual comparison.

## Keep the pointer still during separation

Start a guided Spire flight. At T+55 s, leave the pointer over **Stage 01**. Its popup names Light Kite and the Fallow separator and explains the effect of taking control. Let the pilot separate the stages. At T+142 s the button should be disabled and say **Stages complete**. Its description and any remaining tooltip should read “No more engines or separators to activate.”

A separate native replay held the pointer at (93, 716) while advancing the flight from tick 6,600 to 17,040. The first draw after separation and the settled draw showed the disabled state. Guidance remained in control. The hover sent no pilot command.

## Check a crowded stage

The same `flight_view` test builds two radial groups of Spur motors around a Harbor and an Anchorage tank, with a Consort engine underneath. All 103 motors belong to Stage 00.

1. Hover over Stage while paused. The full list is taller than the window. Check for **Light 103 motors** and **Enter** between the rail and the dial.
2. Keep the pointer still and start Guide at tick zero. The existing popup should add the warning about taking control and cutting throttle. Lit solid motors keep burning.
3. Press Enter once. The test expects one manual handoff and one staging event. All 103 motors light without advancing the clock.

The popup tries a wider column before falling back to a count. The full hardware list, including part IDs, stays in the Stage and rail descriptions. The rail itself displays part names.

## Accessibility

On Debian 13 a separate reader compared the descriptions of exterior Stage, Full and Cut and map Cut over Linux AT-SPI. All four guided descriptions gained the warning at the pad and again at T+1 s. The same ten controls per run were reachable before and after the change. Their names and bounds matched. The full accessibility audit still exited 1 on both builds with one unresolved child in the tree. [Issue #283](https://github.com/NightTrek/open-space-program/issues/283) tracks that problem. Speech output and physical gamepad behavior remain unverified.

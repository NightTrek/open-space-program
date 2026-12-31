# Keeping a map confirmation on the map

Open-Orbit-Task M50-162 · [Issue #455](https://github.com/NightTrek/open-space-program/issues/455)

A camera change can close **Clear pin** while it has keyboard focus. The gold outline shows where the next Enter or Space will go. It should move to **Find ship** as soon as the pin disappears.

## Start a disposable flight

Use stock Spire on Vela. The original build can separate the rocket during this test. Start a fresh flight for each key.

1. On the paused pad, press **Z** for full throttle, then **Enter** to stage. Press **Space** to run at 1×. Press Space again near T+2 s to pause with one stage still available. The automated flight stops at exactly tick 240.
2. Press **M**. Check that the camera button says **Inertial**. Click halfway along the forecast ruler, then press Tab until **Clear pin** has a gold outline.
3. As a control, press Enter or Space directly. The pin disappears, **Find ship** gains focus and the camera stays in Inertial. Both builds do this.
4. Pin the midpoint again and return focus to **Clear pin**. Press and release **C**. Keep the mouse still and wait for **Ground track** to redraw.

| Midpoint selected | Direct confirmation |
| --- | --- |
| [![The gold outline surrounds Clear pin](pin.png)](pin.png) | [![Focus moves to Find ship in the Inertial view](direct.png)](direct.png) |

## Confirm after switching cameras

Both maps switch to **Ground track**. Look just above the ruler at the bottom right. The original loses the outline after the redraw. The corrected view keeps it on **Find ship**.

| Original after C | Corrected after C |
| --- | --- |
| [![No map action has focus](lost.png)](lost.png) | [![Find ship has the visible focus ring](ring.png)](ring.png) |

Once the new camera has drawn, press one key. Start a fresh flight for the other key.

| Key | Original | Corrected |
| --- | --- | --- |
| Enter | [Stages complete](stage.png) appears at the upper right. One stage request splits Spire in two. Four parts remain on the active craft. | [Find ship centers the map](ship.png). Seven parts stay together. |
| Space | [The upper left speed changes to 1×](play.png). | [The map centers and the game stays paused](ship.png). |

The two corrected results are identical. The clock reads T+2 in the original Space image because the rate changed before the next physics step. The highlighted speed distinguishes the two states.

**Deliberate shortcuts.** With the focus outline on Find ship, press Escape. The outline should disappear. Space now toggles play and pause. Enter should command the next stage. Use a disposable flight for that last check.

## Release a held click after changing cameras

The table shows the expected behavior on the corrected build. For each row start a fresh flight and follow step 1. Press **M** and check for **Inertial**. At 1280 × 800 click the midpoint of the ruler at (640, 721). Press and hold the left button at the center of **Find ship** (774, 681).

| While still holding the mouse | Mouse-up | Next key |
| --- | --- | --- |
| Leave the keyboard alone. | Release on Find ship. The map centers. No button has keyboard focus. | Space plays. Space again pauses. Enter commands the next stage. |
| Tab to **Clear pin**, press and release **C** and wait for Ground track. | Release on Find ship. The map stays off center. Find ship has the outline. | Enter centers the map once. The flight stays paused. |
| Tab to **Clear pin**, press and release **C** and wait for Ground track. Move to empty plot space at (74, 298). | Release there. No click or pan should occur. The outline stays on Find ship. | Enter centers the map once. Spire stays in one piece. |

Repeat the last two rows with Space in place of Enter. Check the outline after mouse-up and **before** pressing the key. In both cases the map should center once without starting the clock. The registered test releases on Find ship. The empty plot release is a separate X11 check.

Try two more canceled clicks on the corrected build. After C, keep holding the mouse and move over **Help**. Release there in the first trial. In the second, move back over Find ship before releasing. Help should remain closed and the next Enter should center the map once.

A normal mouse press hands shortcuts back to the pilot. If Tab and C have given the keyboard a new destination, releasing the mouse must preserve it.

## Hold the controller button

With Clear pin focused, press C and hold **A** for at least five frames. The map should center once. Release A, then press it again. The replay counts a second activation even though the map is already centered. In a fresh run, hold A on Clear pin first. It should clear the pin. Switch cameras with C before releasing A. Find ship should wait for a fresh press.

## Reproduce the timing checks

Run from the project root with Godot 4.7.2 and a display for the second command.

```sh
set -eu
python3 -B tools/check.py --suite clear_focus --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite clear_focus --rendered --phase-timeout 0 --jobs 1
```

The [test](../../../tests/sandbox/clear_focus.gd) dispatches inputs through the game viewport. It covers both camera directions, confirmation while C is still down, confirmation after redraw and simulated controller A. It also checks an ordinary zoom, a different focused button and Shift+wheel shortening the forecast. A shortened forecast clears the pin. Even if Enter or Space arrives in the same frame, only **Find ship** should fire.

**Reverse navigation.** Repeat steps 1 and 2. With Clear pin focused, hold Shift and scroll down one notch over the map. Press Tab immediately with Shift still down, then release Shift. The previous stop from Find ship should be the visible **AP** event. Press Enter to pin that apoapsis. On a fresh flight repeat the sequence, this time waiting for the shorter forecast to redraw **before** Shift+Tab. Neither route should focus the retired Plan burn button.

**When AP disappears.** Start with a fresh, unshortened forecast each time. Repeat steps 1 and 2. Hold Shift and scroll down six notches in quick succession. Press Tab immediately with Shift still down, then release Shift. The forecast now ends just before apoapsis. After redraw, **Fit** should have the outline. Enter or Space should fit the view once and leave Spire paused. Try each key on a separate launch.

**Starting on AP.** Repeat step 1, open **M** in Inertial and leave the path unpinned. Tab to **AP**. Hold Shift, scroll down six notches and release Shift without pressing Tab. Check for the **Find ship** outline after redraw. Confirmation should center the map without fitting the forecast.

The test checks button activations, flight commands, parts, control owner, tick, rate, scheduled burns and the saved session. The original game uses revision [d5a30811](https://github.com/NightTrek/open-space-program/commit/d5a30811a3afb2617327a9828fb00c1cd75302a5). The suite has 179 ordinary checks and two rendered captures. These show the pin and the camera change. A separate native replay supplies the direct and post-confirmation frames. All are unscaled 1280 × 800 game captures.

## Keyboard focus and Linux accessibility

A separate Linux check used X11 input in a private display at 1280 × 800. Click the midpoint, Tab seven times, press C and wait for the Ground track redraw before confirming. The original loses focus. With the change, Find ship keeps its outline and centers the seven-part craft. I also held the left button over Find ship through Tab and C. An intermediate fix kept the outline until the mouse came up, then lost it. The corrected build kept it after release for both keys. These checks used the window system. The registered suite dispatches events inside Godot.

For the X11 cancellation check, hold at (774, 681) and move with the left button down to (74, 298) after the camera changes. Release there, then confirm. I ran Enter and Space on each build, with the key press one frame after mouse-up. The original staged on Enter and played on Space. Both corrected runs kept Find ship focused after release and ended at the first centering action, still paused on tick 240 with one vessel and its next stage available.

A second X11 pair recorded each step and sent Enter two process frames after the outside release. The first 11 pictures matched, through the Tab to Clear pin. After mouse-up, the [original](lost.png) and [corrected](ring.png) pictures were byte-identical to their respective images above. Pressing Enter matched [stage separation](stage.png) on the original and [centering](ship.png) on the fix.

Check the accessibility tree independently of the outline. With the game window active, inspect it through AT-SPI from a fresh client at each stop. On Godot 4.7.2 the focused states of the two buttons match the visible result.

| Stop | Focus among these two buttons |
| --- | --- |
| Pin the midpoint and Tab to Clear pin | Clear pin |
| Press C | Find ship |
| Press Enter | Find ship |
| Press Escape | Neither |

**The full accessibility audit still fails on 4.7.2.** The hidden Clear pin button remains in the tree at all three later stops. An unrelated child path also fails to resolve, including before the switch. The original build already has both problems and loses focus after C. A diagnostic run on Godot 4.8 retired the hidden button and resolved the child path. The original still lost focus on 4.8. These are accessibility API observations. Spoken output, physical controllers and switching windows during a held key were outside this check.

# Holding a burn through Fit

Open-Orbit-Task M50-158 · [Issue #443](https://github.com/NightTrek/open-space-program/issues/443)

On the transfer to Orra, **Burn 1** corrects the course in 49.11 days. **Burn 2** slows Spire for capture in 99.86 days. The separate **+99.88 d** reading marks closest approach. Fit moves the camera. If you press one burn and the other moves under the pointer, releasing should leave your original preview in place.

## Try it at the 10 Gm scale

1. Use the paused Spire departure in the [parking journey](../../../tests/astrodynamics/parking_day.gd) at **T+633:07:07**. Confirm two burns remain armed.
2. In **Orbital atlas**, select Orra, open **Target** and choose **All worlds**. Leave the initial 3D orientation. Select **Now**.
3. At 1280 × 800, drag the chart from (804, 353) to (584, 298) with the left button. Coordinates are measured from the upper left corner of the game window.
4. Move to (294, 479). Check **PREVIEW +49.11 d**. Hold the left button on the diamond for Burn 1.

| Now | Holding Burn 1 after the pan |
| --- | --- |
| [![Both scheduled burns at Now](now.png)](now.png) | [![Correction preview at 49.11 days](held.png)](held.png) |

**Release after Fit.** Keep the pointer still. Tap **F**, wait for Fit to redraw the chart and release the mouse button. The diamond at that pixel now belongs to Burn 2.

| Before | After |
| --- | --- |
| [![The release pins capture at 99.86 days](before.png)](before.png) | [![The correction remains a preview at 49.11 days](after.png)](after.png) |

The lower left should still show **PREVIEW +49.11 d**. **Advance to pin** stays disabled. Choose **Now** and click (294, 479) again. This deliberate click should show **PIN +99.86 d** and enable **Advance to pin**. Stop there. The clock, target and both armed burns should be unchanged.

**Releasing before the redraw.** The automated journey also sends the mouse-up immediately after F in the same frame. The readout and available actions should agree with the visible comparison above, even if the release is too fast to reproduce by hand.

### Fit immediately before pressing

The same error can happen if the controller sends Fit first and the left press arrives before the new chart is drawn. The pilot still sees the correction. Keep the pointer at (294, 479). The automated journey sends F and the press together, then releases either immediately or after the new chart appears. The correction must stay at **PREVIEW +49.11 d** in both cases. Click once more on the newly drawn diamond to pin capture.

As a control, zoom at the pointer with the wheel before pressing. When the same scheduled correction still owns that point, the click should pin it.

## Check the click timing

The regression also uses a short forecast with a burn at 180 seconds. Follow the span in the upper controls and the selected time in the readout.

| Action | Expected selection |
| --- | --- |
| Hold a blank point on a 150 s forecast. Tab to Span, type 183 and commit it before releasing. | The burn that just appeared cannot take that release. |
| Press a burn while Span contains an unfinished edit. Let the press commit the edit and restore the original span before releasing. | The original burn can still be selected. |
| Expand a 183 s forecast with Shift and the mouse wheel. Immediately click the visible burn caption, before the new plot draws. | The same order is still in the forecast. The readout pins 180 s. |
| Release three pixels from a press within the caption, then repeat at four pixels. | Three pixels count as a click. Four leave the prior selection alone, even without an intervening motion event. |

The tests dispatch these inputs before and after a redraw where timing matters. They also compare the saved flight and the schedule after clicking.

## Keep a burn through a shorter forecast

Pin **+123 s** on a 160 s forecast with a scheduled burn at **+150 s**. Hold the left mouse button on the burn caption without moving the pointer.

1. Hold Shift and scroll down one notch. Let the chart redraw. The forecast now ends at about 131.15 s. The burn is outside it.
2. Scroll up one notch with Shift still held. Release the mouse button. The pin should move to **+150 s**.
3. Repeat, waiting for a redraw after each notch. The pin should reach the same time.

The first press belongs to the visible burn. If you start a new click while its caption is absent, restoring the span cannot give that new click to the burn. The same rule protects a newly exposed endpoint. Replacing the order or typing a new duration during the gesture can also change what the pilot is looking at. The tests check these paths separately.

The forecast can return to a slightly different floating-point value after two opposite wheel steps. The regression checks the actual returned value and the unchanged command. It also checks grouped steps, repeated pairs and a typed duration that looks the same in the readout.

### Check a fresh press before redraw

Zoom one step over the bare diamond. Press it before the chart redraws. The [test](../../../tests/astrodynamics/atlas_press.gd) holds the pointer over that same pixel through two changes.

- If the order moves from +150.00 s to +150.01 s, release must leave the original +123 s pin alone. The rounded screen position can be identical.
- If the same order disappears during a span change and returns to its original position and time, release must pin +150 s. Opposite wheel steps return the 160 s span to slightly above 160 in floating point.

This follows the [agreed selection rule](https://github.com/NightTrek/open-space-program/issues/443#issuecomment-8246143397). Check the scheduled burn under the pointer at press and release. A different order under the old pixel cannot take the click.

## When two worlds share a pixel

The [overlapping disk test](../../../tests/astrodynamics/atlas_press.gd) places Vela and Skein under the same point on the chart. Both disks are inside the plot. Skein is closer to the viewer. Fit moves the pair clear of the compass, and Vela’s name appears on the next draw. Keep the pointer still.

| Press | Release | Target |
| --- | --- | --- |
| Before the name appears | Before it appears | Skein |
| Before the name appears | After it appears | Skein |
| After the name appears | After it appears | Vela |

The last row checks a new click. Timing the release differently cannot turn the middle row into a new click. The test checks the selected world, Target panel, paused clock, craft and burn order after each gesture.

## Repeat the checks

Run these commands from the project root with Godot 4.7.2 and a display available.

```sh
set -eu
for suite in atlas_press parking_day
do
    python3 -B tools/check.py --suite "$suite" --phase-timeout 0 --jobs 1
    python3 -B tools/check.py --suite "$suite" --rendered --phase-timeout 0 --jobs 1
done
```

The parking journey generates its own departure checkpoint. Its `VOYAGE.hold.immediate.cancel` and `VOYAGE.hold.drawn.cancel` checks dispatch the release before and after the next chart paint. Both check the original preview and a separate fresh click. The two `VOYAGE.preclick.fit` checks ending in `selection` exercise Fit immediately before the press. The [Atlas input checks](../../../tests/astrodynamics/atlas_press.gd) also cover a changing frame, a countdown across pause, a replaced or retimed order and a flight that moves in the list or leaves it.

All four images are original 1280 × 800 Godot frames from a separate replay of the same departure. **Before** uses [8661e426](https://github.com/NightTrek/open-space-program/commit/8661e426bbaa37c9fb626b594c62ce7c1c191029). The initial and held views match on both builds. The corrected release looks exactly like the moment after Fit, before releasing.

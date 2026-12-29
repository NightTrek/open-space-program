# Pick the right time near Skein

In the Vela system view, **Closest** and **PE** can share one diamond. They occur at the same time in this flyby. **Encounter** marks an earlier event on the same path. Its name used to cover the diamond and take the click.

## Compare the same click

These are native 1280 × 724 captures of the Atlas panel on [67ac91f4](https://github.com/NightTrek/open-space-program/commit/67ac91f4db85131981b5f98f44b3283c64226ee5) and the revised build. The test starts Dart in a circular orbit around Vela, schedules only the departure burn and keeps the clock paused.

| Action | Earlier build | Revised build |
| --- | --- | --- |
| Select **Vela system** and **Plane**. Use a 9500 s span and inspect +9200 s. Follow the two lines from Closest and PE. | [Encounter covers the point](flyby_before.png) | [The three names stay separate](flyby_after.png) |
| Press and release on the shared diamond. Read **Delay** and the altitude beside **Skein**. | [+7770.4354 s, 556.17 km](pin_before.png) | [+9236.0641 s, 120.00 km](pin_after.png) |

Try the labels and the **Inspect event** list as well. Both Closest and PE should select the shared time. Encounter should still select the earlier entry. The [two-Spire reproduction](https://github.com/NightTrek/open-space-program/issues/365) uses a different flight and burn schedule, so its times differ.

## Check the companion flight

The second setup uses two Darts, a 120 s span and a companion near the top edge. The pointer stays on the coast about 90 seconds ahead.

| Setup | Earlier build | Revised build |
| --- | --- | --- |
| With a draft burn at +90 s | [The flight name covers the burn](draft_before.png) | [The name moves left](draft_after.png) |
| Without that burn | [The preview covers part of the name](hover_before.png) | [The preview passes behind it](hover_after.png) |

With the burn, releasing the pointer pins +90 s and keeps Skein selected. Without it, the same action on the name selects Flight 42. Moving the pointer must not send a command or advance the flight. A pin reserves room for its ring. An unpinned preview can pass under a label, so it does not push the label away from the pointer.

## Zoom beside the compass

Repeat the companion setup without a burn. Drag the plot until the companion sits 12 pixels from the right edge and 110 pixels below the top of the plot. Point at the ship and scroll up one notch. Its name and **NOW** should both fit to the left of the ship. Click the name. **Target** should open for Flight 42. The range should still be paused at the same time.

## Follow a moving moon

Start the two Darts in circular orbits at radii of 5900 km and 4750 km. Set the range clock to 17300 s. Keep Orbit open, set the span to 2000 s and choose **Vela system** and **Plane**. The points below are measured from the top left of the plot.

| Action | Earlier build | Revised build |
| --- | --- | --- |
| Move to (520, 96) on **42 Dart**. The path previews +1248.1537 s. | [The preview ring obscures the name](moon_before.png) | [The name stays under the pointer](moon_after.png) |
| Start fresh. Right-drag from (300, 350) by (170, 82). Move to (488, 197) to preview +2000 s. | [The name starts beside the active ship](globe_before.png) | [The name sits beside its own square, clear of Skein](globe_after.png) |

Release over the name in the first view. **Target** should open for Flight 42 at the same preview time. A moving world can pass behind the name under the pointer. In the rotated view the pointer is on the path. Move away and return. The name and moon should return to their previous positions. A click pins +2000 s. Neither preview advances the clock or starts a burn.

## Reproduce

Run both commands from the project root with Godot 4.7.2. The rendered run needs an available display.

```sh
python3 tools/check.py --suite atlas_occlusion --phase-timeout 0 --jobs 1
python3 tools/check.py --suite atlas_occlusion --rendered --phase-timeout 0 --jobs 1
```

The [test](../../../tests/astrodynamics/atlas_occlusion.gd) checks which event the centre of each label picks, the press and release, the time field, flight and schedule snapshots, and the command log. The rendered run also checks all six captures. This test covers the pictured arrangements. A moving moon can still shift a label, and an exceptionally wide name may run out of room.

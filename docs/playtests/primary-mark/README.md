# Find Orra on the inbound pass

On the fitted flight map the entire planet can fit under the periapsis diamond. Look along the line from the diamond to **Periapsis · Orra**. The first number below it tells you how long until closest approach. The second gives the predicted altitude there.

| Before | With the primary named |
| --- | --- |
| [![The event showed only Periapsis](before.png)](before.png) | [![The same marker now names Orra](after.png)](after.png) |

## Try it on the flight deck

1. Follow the [Spire transfer from Vela](../../25-interplanetary.md#compare-the-rehearsal-and-the-flight) through the correction burn. Pause just after **Gravity   Star → Orra**, while the final burn is still pending. The recorded flight shows **Burn / Coasting** and 1,253.5 kg of propellant.
2. In the detailed **F3** view choose **Map**, **Inertial** and **Fit**. Leave the clock paused. At the 20.0 Mm scale the planet spans about 3.4 pixels. The diamond covers it, so its existing caption names Orra.
3. Place the pointer on the diamond and use the wheel to zoom in. Move the pointer away from the path. At the [2.0 Mm scale](medium.png) the planet comes into view and the caption returns to **Periapsis**. Drag the map to centre Orra and zoom further to see [the 500 km scale](close.png).
4. Choose **Fit**. The name returns with the wide view. The forecast still shows **+1.53 d · 120 km**. The open path is a gravity-only prediction. The pending capture burn will change it.

The four images above show the same paused approach at 1280 × 800 in Godot 4.7.2. The replay resumed a saved correction 0.125 s after ignition, then advanced 599.996732899 s and 4251664.55 s to tick 1,293,002,924. Those intervals apply only to this checkpoint. Use the gravity change and the pending burn as landmarks on another flight.

## Hold a pin while zooming

Click the path on the periapsis diamond, then scroll up twice over that point. Move the pointer away. At this scale the disk extends beyond the diamond, but the solid centre of the pin still covers it. **Periapsis · Orra** should remain readable. The label belongs to the solved low point. The pin selects a nearby sample on the path, so its time and altitude can differ. In the two frames here the pin is at 128.24 km and periapsis is at 120 km.

| Same pin after two zoom steps | Name retained |
| --- | --- |
| [![The pin covers the world and the caption omits its name](wheel-before.png)](wheel-before.png) | [![Orra stays in the caption beside the pin](wheel-after.png)](wheel-after.png) |

Click empty space to clear the pin. The heading stays at the same zoom. Using the pin’s footprint at the event keeps the text steady as you move across nearby samples. Zoom farther in to see the planet and restore the shorter label.

## Check the map in isolation

The [regression](../../../tests/projection/primary_mark.gd) starts with an inbound orbit generated in the test. These two frames show that orbit after a pan, with the cursor on the outbound leg. Look for space between the orange ring on the path and the altitude.

| Original hover | Revised hover |
| --- | --- |
| [![The orange ring covers part of 120 km](hover-before.png)](hover-before.png) | [![Periapsis and Orra remain readable beside the path](hover-after.png)](hover-after.png) |

The test moves the pointer from (368, 307) to (369, 307) in chart coordinates. The preview follows the pointer. The caption stays put as you cross that pixel and pin the point. A second pan brings the ship arrow through the usual caption position. Both cases check legibility and return to Fit. The test also covers ground track, compact events and a planet visible clear of its marker.

```sh
python3 tools/check.py --suite primary_mark --phase-timeout 0 --jobs 1
python3 tools/check.py --suite primary_mark --rendered --phase-timeout 0 --jobs 1
```

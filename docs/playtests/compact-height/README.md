# Compare altitudes on the compact map

Open **M** on a paused flight around Star. The top display follows the ship. The bottom **Centre altitude** follows the time you are inspecting. Hover **AP** or **PE** to read the height at that event without moving the pin. Only the two readings at **Now** should agree by construction.

## Three views of the same orbit

| View | What to check | Original | Revised |
| --- | --- | --- | --- |
| Now | Both altitude displays read 19.995 Gm. Hovering AP shows 26.884 Gm at +91.87 d. | [Before](before.png) | [After](after.png) |
| Quarter orbit | Preview the first quarter of the ruler and click it. The pin reads 24.988 Gm at +51.85 d. Hovering PE shows 19.681 Gm. The ship still reads 19.995 Gm. | [Before](pin-before.png) | [After](pin-after.png) |
| Pass 47 | With Help open, the pin reads 24.585 Gm at +9588.32 d. Hovering AP shows 26.884 Gm at +9632.67 d. The **Vela system** button should remain visible above the reading. | [Before](later-before.png) | [After](later-after.png) |

The pictures come from Godot at 1280 × 800. The test advances the range to 420 s before rollout. It places the ship 10 km inside Vela’s gravity boundary, moving outward at 600 m/s with a tangential component of −530 m/s. After another 30 seconds, the ship is in Star’s frame. The range clock is at 450 s and the ship clock reads T+00:00:30.

## Replay the checks

Run from the project root with Godot 4.7.2. The second command needs a display.

```sh
python3 -B tools/check.py --suite map_worlds --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite map_worlds --rendered --phase-timeout 0 --jobs 1
```

For the last view the test clears the pin, opens **Help** and sends 21 upward wheel steps over the ruler with Shift held. It clicks the nearest pixel to 46¼ orbital periods, pans the plot 255 pixels to the right and hovers AP. **Fit** and **Done** return to the original camera and forecast. The test compares the paused session before and after.

The rendered checks compare letter shapes in the 156 px field and hover panel. Separate checks read the AP and PE accessibility descriptions. The signed boundary cases use temporary copies of the marker. They restore the actual forecast before the pointer moves. The test supplies input through Godot’s viewport. It does not test a physical wheel or screen reader.

## Try a flown transfer

On the [Spire flight to Orra](https://github.com/NightTrek/open-space-program/blob/1e6ec7cf25cab58ff972024e12682e9070ff7f1f/docs/playtests/orra-name/README.md), stop at step 5, after departure at T+633:07:07. Return to Flight, stay paused and open **M**. At **Now** both displays should show 19.723 Gm. Inspect AP and PE in turn. AP reads 24.605 Gm and PE rounds to 19.723 Gm. The time and selection distinguish PE from Now even when the rounded heights match.

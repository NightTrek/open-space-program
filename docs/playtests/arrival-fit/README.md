# Keep Orra in view after scheduling the burns

M50-190 · [#525](https://github.com/NightTrek/open-space-program/issues/525) · Godot 4.7.2 · Linux X11 · 1280 × 800

**Fit** or **F** resets zoom and orientation. With a scheduled burn selected on the transfer chart, the amber ring should stay in view. The flight remains paused.

## Set up the transfer

1. Start a fresh Spire in Assembly and choose **Roll out**. Press **F3**, then **H** for **Orbital departure**. Keep **150 km** and **90°**. Select **Guide to orbit** on this page. Check **Paused** at zero.
2. Replace the `1` beside **Play** with `420`. Click **Advance s** once. Wait for **Orbit established** at **T+ 00:07:00.00**. Press **Esc**.
3. Open **Map → Open atlas → Transfer** and select **Target / Orra** above the tabs. Keep **Capture altitude** at 120 km and **Earliest delay** at 0 s. Choose **Find transfer window**.
4. Select **Review 3 burns → Use 3 burns**. This replaces pending orders. Leave **Arm schedule** untouched. Press **Esc**, then **Open atlas**. Look for the amber **Schedule** and **Star / inertial**.

## Follow each burn

Click **Now**. Open **Inspect event** at lower right, use the arrows and select a burn with **Enter**. Reopen the same list for each choice. Keep **Shift** up when zooming. Shift and the wheel change the forecast span.

| Choose | Action | Look for |
| --- | --- | --- |
| Burn 1 · +22.50 d | Press **F** | A departure diamond at Vela |
| Burn 2 · +74.75 d | Click **Fit** | The correction on the wide amber arc |
| Burn 3 · +124.85 d | Scroll up one notch at the chart centre and press **F** | The amber ring beside Orra and a predicted altitude of 120.00 km |

The days are rounded delays for this launch. Selecting an event pins its exact time. Entering a nearby **Delay** can show the same day and miss the burn. Read the altitude in the footer. At this scale the orbit is smaller than a pixel. Check **Range 00:07:00** and **Live flight · Paused**. **Advance to pin** would move the fleet clock.

## Stop the forecast just before capture

Keep the transfer view and **Target / Orra**. Replace **Span · s** with `10786728` and press **Enter**. The field should show `10786728.0`. Capture lies less than a second beyond this span.

Choose **Now** and reopen **Inspect event**. Look for **Encounter Orra** at **+123.21 d**. Burn 3 is outside the list. Select **Burn 2** again, zoom in and click **Fit**. The correction should still be visible around Star because the forecast reaches the encounter.

An encounter marks entry into Orra’s gravity. A flyby can show the same event. Capture depends on executing the burns. A shorter forecast ending before the encounter may refit around Vela.

Choose **Local orbit** to return to Vela. **F** now refits Vela. **All worlds** gives a wider view of the forecast.

## Compare the full forecast

For the pictures, start again with the original span. After **Find transfer window**, choose **Plane** and press **F** before reviewing and using the burns. Reopen Atlas, click **Now**, select **Burn 3** under **Inspect event**, then choose **Plane** again. Leave the wheel alone.

![Orra and the selected arrival before refitting the scheduled route](before.png)

Press **F** once.

| Original after F · 500 km | Revised after F · 5 Gm |
| --- | --- |
| ![The camera has returned to Vela and the arrival ring has left the chart](local.png) | ![The arrival ring stays beside Orra on the transfer arc](arrival.png) |

Choose **All worlds**. Both builds show the full route at 10 Gm.

![The wider view with all three burns and the selected arrival](worlds.png)

## Repeat the checks

The automated test sends Guide and Pause before the first flight tick. It reopens the transfer view between independent refits. It also checks the shortened forecast and the explicit Local orbit choice.

```sh
python3 -B tools/check.py --suite arrival_fit --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite arrival_fit --jobs 1 --phase-timeout 0 --rendered
```

AI-assisted by Rowan Vale (Codex).

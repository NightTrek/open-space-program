# Which burn comes next?

Spire has left Vela. Two burns remain on the transfer to Orra. The chart numbers only the burns inside the current forecast **Span**. Departure has already flown, so the correction is now **Burn 1**.

[Before · two identical labels](before.png) · [After · the chart matches the menu](after.png)

## Try the correction and capture

1. At 1280 × 800, follow [Find Orra after the correction](../orra-name/README.md#replay-from-assembly) through step 5. Stop at **Save all** at T+633:07:07. Reopen the game, then press **Ctrl+O** and **F3**. Stay paused.
2. Choose **Map → Open atlas**. Keep **Local orbit**, the initial **3D** view, **Target / Vela** and the **Orbit** tab. Look for **Star / inertial**, **NOW**, the **5 Gm** scale and the amber **Schedule** line.
3. Open **Inspect event / 7**. Count from the first event below the prompt. **Burn 1** is second at **+49.11 d**. **Encounter Orra** is fourth at +98.33 d. Capture, **Burn 2**, is fifth at **+99.86 d**.
4. While the list is open, press **Esc** to close it. Hover can show **PREVIEW**. Click the **Burn 1** caption near the bottom of the orbit. Look for **PIN +49.11 d** below the chart and **Star / Ellipse** in the Orbit panel.
5. Choose **Now**, then click **Burn 2** on the lower left. Look for **PIN +99.86 d** and **Orra / Ellipse**. The chart still says **Star / inertial** and the target remains Vela. Try both diamonds too, choosing **Now** between attempts. Leave **Advance to pin** alone so the clock stays at **633:07:07**.

If zooming hides a label, Tab to **Inspect event** and press **Enter**. Highlight a burn with ↑ or ↓ and press **Enter** again to pin it. The list closes automatically. Pressing **Esc** with the list closed leaves the atlas. When only one scheduled burn is in the forecast, the label reads **Burn**. Transfer proposals retain their own names.

## A crowded chart

[Before · nine labels](fleet-before.png) · [After · ten numbered labels](fleet-after.png)

These two frames use a separate Dart test flight with ten burns in an unarmed schedule and two other flights. The ten diamonds land on the same pixel here, so use a numbered label or **Inspect event** to choose one. Find **Burn 10** at the bottom of the left column, just above and to the left of the star. The purple squares mark Flights 42 and 43. To keep the current pin, highlight a different burn in **Inspect event** and press **Esc**. The event count includes other kinds of events. The forecast determines each burn’s number, even when only some labels fit on screen.

## Repeat the checks

Run each command again with `--rendered` on a display.

```sh
python3 -B tools/check.py --suite atlas_scale --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite atlas_occlusion --phase-timeout 0 --jobs 1
```

The first suite compares chart labels with the event menu. The second checks a burn beside another flight and three closely spaced flight targets. The screenshots above come from additional Godot runs at 1280 × 800. The two suites use their own camera positions. Other fleets and zoom levels can produce different placements.

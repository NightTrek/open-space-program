# Check a pin before advancing the flight clock

**Advance to pin** moves live time. An unfinished Delay such as `1e-` should leave the flight paused. Keep the old pin for reference, fix the number or select a new pin. **Now** clears the pin.

| In Orbital atlas at T+420 s | Original | Updated |
| --- | --- | --- |
| Replace a 12 s delay with `1e-` | [Old number returns](click_before.png) | [Draft retained, Advance disabled](click_after.png) |
| Correct the delay to 5 s | [Warning persists](correct_before.png) | [Ready for +5 s](correct_after.png) |
| Interrupt an Orra arrival preview | [Old arrival still actionable](orra_before.png) | [Preview preserved with a correction prompt](orra_after.png) |

These are original 1280 × 800 frames from Godot 4.7.2. Each shows the moment the mouse button goes down. The clock readings below were checked separately after release.

## Make the short jump

1. Start a fresh workshop with **Spire** on **Vela**. Choose **Roll out**. Press **F3**, then **H** for **Orbital departure**. Keep **Height** at 150 km and **Bearing** at 90°. Choose **Guide to orbit**.
2. Stay paused. Enter `420` beside **Play** and click **Advance s** once. Wait for **Orbit established**, **T+ 00:07:00.00** and **Paused**. Press **Esc**. Choose **Map M**, then **Open atlas**.
3. Set **Delay** to `12`, press **Enter** and check **PIN +12.0 s**. Replace the number with `1e-` and click **Advance to pin** directly. Check that the draft remains, **Enter 0 or more seconds** appears above the field and the clock stays at **00:07:00**. In a separate T+420 s run, repeat the edit. Press **Enter** after typing `1e-`, then click **Advance to pin**. The clock should again stay at **00:07:00**.
4. To compare the corrected input, start again at T+420 s. Pin `12`, submit `1e-` with Enter and leave Advance alone. Replace the draft with `5`, press **Enter** and check that the warning clears. Click **Advance to pin** once. The clock should stop at **00:07:05**. In the original build, each of the two invalid clicks took its own flight from **00:07:00** to **00:07:12**.

## Inspect the long route safely

In a fresh copy of the paused orbit, open **Target / Skein** and choose **Target / Orra**. Choose **Transfer** and **Find transfer window** with 120 km capture altitude and zero earliest delay. Check the amber path and **PIN +124.85 d**. Replace **Delay** with `1e-`, press **Enter** and inspect the control. **Stop there.** Advancing time does not adopt the three proposed burns.

The long-route screenshots came from a separate scripted test. It disconnected the live clock receiver first, typed the same draft and pressed Advance directly without using Enter. The original requested 10,786,728.47 seconds. The updated build sent no request. Neither run advanced the flight or flew the transfer.

## Repeat the checks

Run the [Delay regression](../../../tests/astrodynamics/atlas_delay.gd) alongside the [time field checks](../../../tests/astrodynamics/atlas_time_fields.gd) from the project root. The rendered commands require a display.

```sh
for suite in atlas_delay atlas_time_fields
do
    python3 tools/check.py --suite "$suite" --phase-timeout 0 --jobs 1
    python3 tools/check.py --suite "$suite" --rendered --phase-timeout 0 --jobs 1
done
```

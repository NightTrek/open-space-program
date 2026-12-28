# Read a transfer as you zoom out

Spire is in a 150 km parking orbit around Vela. The amber path goes to Orra. The mint path shows where Spire will coast without the proposed burns.

| View across the plot | Original | Revised |
| --- | --- | --- |
| Fitted, 91 million km | [Before](fit-before.png) | [After](fit.png) |
| Wide, 211 million km | [Before](wide-before.png) | [After](wide.png) |
| Distant, 468 million km | [Before](far-before.png) | [After](far.png) |

![Wide view showing Depart, Correct, Capture and Orra without the repeated local altitude labels](wide.png)

## Repeat it

1. Follow [Select the three burns](../../25-interplanetary.md#select-the-three-burns). Pause at T+420 s, open the atlas, select **Orra**, then **Transfer → Compare**. Keep 120 km capture altitude and zero earliest delay.
2. After 70 trials, select the fourth cell in the last row, **Prograde**, 50% correction. Choose **Show on atlas**. This gives the fitted view. The estimate here was 2,006.04 m/s with capture in 126.33 days.
3. Select **All worlds → Plane**. With the pointer at the centre of the plot, scroll out three steps for the wide view, then four more for distant.
4. At this scale **Capture** is pinned. Watch its diamond while you choose **Depart** or **Correct** from **Inspect event**. The caption follows the selected time. Zoom back in to read the other labels.
5. Click the Capture diamond over Orra. Confirm the same pinned time as the Capture row. Double-click the planet to focus it. The local view still has its detailed events.

## What to check

All 14 events in this flight remain in the menu. A burn and periapsis can share an instant. The burn caption takes priority there. At angles where a caption cannot fit, use its diamond or the list. If several diamonds occupy one pixel, use the list to distinguish them.

The six pictures are unedited 1280 × 800 Godot 4.7.2 renders on X11, taken before and after the change against `b1b994e8`. The clock, vehicle, queue and computed positions matched through the paired run. The estimate was inspected only. No burn was armed or flown.

The `atlas_scale` regression uses a separate circular orbit to exercise the boundaries repeatedly. Run `python3 -B tools/check.py --suite atlas_scale --phase-timeout 0 --jobs 1` and repeat with `--rendered`.

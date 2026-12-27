# One label at apoapsis

The [Burns](../../14-maneuvers.md) forecast calls the highest point **AP** and the lowest point **PE**. This [#235](https://github.com/NightTrek/open-space-program/issues/235) check follows Spire to a 150 km orbit, pauses at T+366 s and sets a draft burn with zero Δv exactly at the next AP. The test uses the solved epoch directly because clicking a sampled curve rounds the time.

## Before

At [6c2378ae](https://github.com/NightTrek/open-space-program/tree/6c2378aef68fa39b4db2e0c9f713e0d3b286a420), the coast legs on either side of the burn each supplied an AP. The two times differed by about 0.71 nanoseconds. Both labels read **+8m 19s** and **150.01 km**.

![Two AP captions beside the same yellow burn marker](burn_labels_before.png)

## After

One AP caption leaves room beside the six handles. The PE and Spire labels remain visible. Both original AP records and the projected path are unchanged.

![One AP label at the draft, PE on the left and Spire above](burn_labels_ap.png)

The overlay reuses a visible card only if the event kind, primary, reference frame, plot pixel and both text lines match, with times at most [10 nanoseconds apart](../../../core/maneuvers/estimate.gd#L71). The planner uses that tolerance at burn boundaries. It can group genuinely distinct events that close together. Later laps keep their own captions even if the displayed days match. If the first caption cannot fit, the next still gets a placement attempt.

## Try a finite burn

Drag **P+** 24 pixels along its arrow, set **Forecast duration** to 525 seconds and select **Rehearse**. Ignition at **+8m 19s** and cutoff at **+8m 26s** have separate labels. The test checks that the live flight and schedule stay unchanged.

![Spire rehearsing a 24 m/s tangential burn with separate ignition and cutoff captions](burn_labels_finite.png)

These are unedited 1280 × 724 desk captures from the automated test in Godot 4.7.2 on Linux with software rendering. With a display, the first command writes new captures to `reports/rendered-burn_labels.images/`. Omit `--rendered` for headless checks.

```sh
python3 -B tools/check.py --suite burn_labels --rendered --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite maneuver_ui --rendered --phase-timeout 0 --jobs 1
```

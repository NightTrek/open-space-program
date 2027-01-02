# Close Sensors without staging

[M50-183 · #510](https://github.com/NightTrek/open-space-program/issues/510) · Godot 4.7.2 · Linux X11 · 1280 × 800

**Close** should use the whole press. If you move to **Stage 0** while still holding controller A, the rocket should wait for you to release A and press again.

## Follow the focus outline

1. Fly a new Spire and leave the clock paused. Press **F3**, click **Sensors** and tap D-pad **Up** to focus **Close**.
2. Press and hold **A**. Focus returns to Sensors. Keep holding A and press **Tab** until the outline reaches **Stage 0**, just past **Cut**. This took 13 Tabs on the pictured flight.
3. Watch the right-hand stage button and the event line at the bottom. A second down from the same controller before release should leave both alone. Release A and tap again. This fresh tap should stage exactly once.

The replay sends the second down through Godot. A physical controller may send only one down during a hold.

| Before · Stage 0 has fired | After · Stage 0 still waits |
| --- | --- |
| ![The right button reads Stage 1 and the event line records Stage 0 at time zero](before.png) | ![The right button still reads Stage 0 and the launch hint is unchanged](after.png) |

Both captures start from the same paused flight. Previously the repeated down ignited Towline at tick zero. The throttle was closed, so thrust stayed at zero and the propellant reading stayed at 25,700 kg. After the fix the captured frame is identical to the one just before the repeat.

## Check the clock too

Open Sensors again. Hold **A** on **Close** and use **B**, D-pad **Down**, then **Right** to reach **1×**. The repeat and release should leave the clock paused. A fresh tap should start it.

```sh
python3 -B tools/check.py --suite report_release --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite report_release --jobs 1 --phase-timeout 0 --rendered
```

The 26 checks use simulated viewport events. They include a second controller, a disconnect, Escape, pointer input and A bound to `ui_accept`. The first failure on [the original code](https://github.com/NightTrek/open-space-program/tree/661561e0c04faa918ac9a7532eaf4a9cca779705) with these tests was `PROGRAM.report_release.stage.repeat`. Both modes went from 21/26 to 26/26.

# Map controls before and after liftoff

Roll out **Spire** from the vertical bay on Vela. Leave the clock paused.
Press **M** for Map. Look for **Ground support · no free coast yet** and
a forecast of **+0.0 s**.

## On the pad

Drag the plot to pan, turn the wheel to zoom and double-click to fit.
In **Inertial**, right-drag to rotate. Press **C** for **Ground track**.
Right-drag pans in this view.

Try clicking the craft, dragging the strip under the numbers and holding
**Shift** while scrolling. With no future sample, the map stays on **NOW**
at **6.03 m** and **0.0 m/s**. The original legend offered all three actions
on the pad. Compare the original [Inertial](before-pad.png) and
[Ground track](before-ground.png) frames.

![On the pad, Inertial offers pan, rotate, zoom and fit](pad.png)

![On the pad, Ground track offers pan, zoom and fit](ground.png)

## During a climb

1. Press **C** to return to Inertial, then **M** to leave Map.
   Press **H** for Departure. Leave **150 km** and **90°** selected.
   Choose **Guide to orbit**, then press **H** to return with flight paused.
2. Enter `60` seconds and choose **Advance**. At **T+ 00:01:00**, press
   **M** and choose **Fit**. The live instruments show **11.12 km** and
   **482.9 m/s**. The map projects a coast under gravity after immediate
   engine cutoff, with no further thrust or drag.
3. Point at the path for **PREVIEW**. Click to pin and move away.
   Hold **Shift** and scroll down over the plot to shorten the forecast.
   The pin clears. Choose **Fit** to restore the full forecast.
4. Drag from the middle of the ruler to the quarter mark. Move away
   and check **PINNED**. Choose **Fit** again. Press **C** for Ground
   track and try the same controls, ending at the three-quarter mark.

| Pinned forecast | Delay | Centre altitude | Inertial speed |
| --- | ---: | ---: | ---: |
| Inertial at one quarter | +27.1 s | 18.38 km | 315.5 m/s |
| Ground track at three quarters | +1m 21s | 12.84 km | 448.7 m/s |

![Inertial pins the first quarter of the coast at 18.38 km](coast.png)

![Ground track pins the third quarter at 12.84 km](track.png)

Both pins leave the clock and live instruments unchanged. Choose **Fit**
to return to **NOW**.

## Verification

The automated route starts guidance and pauses in the same frame on
Flight, then advances exactly 7,200 ticks. It sends pointer and keyboard
events through the sandbox, measures the legend using its draw routine
and compares the live flight, forecast, camera and focus before and
after inspection.

On Linux, all 110 checks passed headless. The rendered run passed those
checks and saved four 1280 × 800 frames. Six checks had failed against
the original legend, one for each unsupported instruction in each view.
Only the gesture text and the time-ruler key changed on the pad. Both
pinned PNGs matched the originals byte for byte. The widest gesture
line used 572 of the available 723 pixels.

```sh
python3 tools/verify.py --suite map_hints --phase-timeout 0 --jobs 1
python3 tools/check.py --suite map_hints --rendered --phase-timeout 0 --jobs 1
python3 tools/check.py --suite centre_altitude --phase-timeout 0 --jobs 1
python3 tools/check.py --suite projection_ui --phase-timeout 0 --jobs 1
```

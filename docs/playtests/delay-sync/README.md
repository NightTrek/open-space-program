# Read the arrival delay after a rehearsal

A transfer estimate puts the arrival pin at **+124.85 d** in this example. Flying the rehearsal brings the pin forward by about 2 h 43 min. Leave **Delay** untouched and it should show the new time as soon as you leave the field.

| Before pressing Tab | After pressing Tab |
| --- | --- |
| [![The field still has focus when the pin moves](focused.png)](focused.png) | [![Delay agrees with the measured arrival](after.png)](after.png) |

## Try it with Spire

1. Use **Guide to orbit** for a 150 km eastbound orbit at Vela. Pause and advance to T+420 s. Keep the clock paused for the rest of the exercise.
2. Open **Map → Open atlas**. Choose **Target**, select Orra, then open **Transfer**. With a 120 km capture altitude and an earliest delay of zero, choose **Find transfer window**.
3. Choose **Fly rehearsal** and immediately click **Delay**. Leave its contents alone as the result arrives. The field keeps the estimate while it has focus.
4. Press **Tab**. Check the arrival pin and the field before clicking anything else. In this flight the pin reads **+124.73 d** and the field changes from **10786728.4669** to **10776930.8917** seconds. [The earlier build left the estimate in the field](before.png).

The regression sends both clicks before the next update so a fast machine can exercise the same sequence. If the result arrives before you can focus the field, use the preview below.

## Try a preview with Enter

Choose **Now** and click **Delay**. Leave the zero alone. Move the pointer to the **Correct** diamond without clicking. Press **Enter** and keep the pointer still. The clock stays at T+420 s. The correction remains a preview and **Advance to pin** stays unavailable.

| Earlier build | Updated field |
| --- | --- |
| [![The preview moved but Delay still shows zero](enter-before.png)](enter-before.png) | [![The delay now matches the correction preview](enter-after.png)](enter-after.png) |

Repeat from **Now**, this time replacing the zero with **12.03125** before hovering. Press **Tab**. Repeat with **19.15625** and **Enter**. The typed value takes precedence and sets a pin. The field rounds the displayed seconds, while the pin keeps the exact time. These actions should leave the proposal, fuel and burn schedule unchanged.

## Repeat the check

```sh
python3 tools/check.py --suite delay_sync --phase-timeout 0 --jobs 1
python3 tools/check.py --suite delay_sync --rendered --phase-timeout 0 --jobs 1
```

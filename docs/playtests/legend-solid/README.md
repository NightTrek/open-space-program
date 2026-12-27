# Why Arch still climbs at zero throttle

A burning solid consumes its own propellant until it runs out. **X** cuts
throttle. The trajectory shows where the selected piece would go under
gravity alone. It leaves out both continued thrust and atmospheric drag.

[Before on ef473182](before.png) · [After on the same tick](arch.png) · [Detached stage](detached.png)

![Arch in the detailed map at 0% throttle and 587.30 kN of thrust](arch.png)

## Repeat the flight

1. In the vertical bay start a new rocket. Place **Wayfinder** first, attach
   **Fallow 160** below it at stage 1, then attach a full **Arch** below the
   separator at stage 0. Roll out on Vela and stay paused.
2. Choose **Full** and **Stage 0**. Advance **2** seconds. Press **X**, then
   **M** to open the map. Use the detailed instruments. At tick 240 the
   throttle reads **0%**, thrust **587.30 kN** and flow **246.1 kg/s**.
   The map says **Solid burns on · plot omits thrust and drag**.
3. Press **C** for Ground track. Advance **0.25** seconds. Propellant falls
   from **9,088.9 kg** to **9,027.4 kg**. Choose **Stage 1** to release the
   booster. The primary coasts and the map says **Gravity only** with
   atmospheric drag excluded.
4. Open **Flights** and select **Stage 1**. The two paths are visible. The
   booster still produces **587.41 kN** and its warning returns.

## Check the detailed legend

The [regression](../../../tests/projection/legend_solid.gd) also flies a
Ketch with disabled, empty and staged solid motors. It checks the change
back to the liquid cutoff forecast after burnout and restores a mid-burn
snapshot. A copy with no valid trajectory tests that a stale warning clears.

The original legend on [ef473182](https://github.com/NightTrek/open-space-program/tree/ef473182ce3beea64cca261bbe93255ab33b6605)
failed six cases beginning with `PROGRAM.legend.after_cut`. The captures
are unedited 1280 × 800 frames from Godot 4.7.2 on Linux. The warning
measures 266 pixels, leaving 51 pixels before the forecast column. Comparing
the two frames at tick 240, all 1,696 changed pixels lie within the caption.

Run again with `--rendered` on a display to check the text and save the
captures.

```sh
python3 -B tools/check.py --suite legend_solid --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite projection_ui --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite solid_forecast --phase-timeout 0 --jobs 1
```

# Reading Spire’s centre altitude

Roll out **Spire** from the default vertical bay on Vela. Keep the clock
paused. Point to **Centre altitude** on the left. It measures the height
of the vehicle’s centre of mass above Vela’s reference sphere.

## On the pad

Spire is resting on the pad. Its centre of mass is 1,600,006.034858 m
from Vela’s centre. Subtract the 1,600,000 m reference radius to get
**6.034858 m**. Flight rounds that to **6.0 m**. Press **M** for Map.
**NOW** shows **6.03 m** at the same instant.

![Spire on its supports with the live gauge at 6.0 m](pad.png)

Press **M** again to return. For the gap beneath the vehicle, press
**L** and look for **HULL CLEARANCE** on Descent. It rounds to **0.00 m**.
Press **L** to return to Flight.

## Inspect the coast

1. Press **H** for Departure. Leave 150 km and 90° selected. Choose
   **Guide to orbit** and press **H** again. The clock stays paused.
2. Enter `60` seconds and choose **Advance**. Wait for **T+ 00:01:00**.
   Press **M** for Map, choose **Fit**, and move the pointer away from
   the trajectory and ruler. The left instrument and **NOW** agree.
3. Point halfway along the time ruler for **PREVIEW**. Click that point,
   then move away. **PINNED** holds the forecast sample. The left
   instruments still show the vehicle at T+60.00 s.
4. Choose **Fit** to clear the pin. The legend returns to **NOW**.

| At T+60.00 s | Centre altitude | Inertial speed |
| --- | ---: | ---: |
| Flight and Map · NOW | 11.12 km | 482.9 m/s |
| Map · PINNED at +54.2 s | 18.96 km | 298.4 m/s |

![The live gauge stays at 11.12 km while the map shows a pinned height of 18.96 km](pinned.png)

The pin is a delay from the current flight time. The map estimates the
coast under gravity after immediate cutoff, with no further thrust or
atmospheric drag. Continuing the guided climb can give a different result.

## Verification

The automated check runs the production sandbox in a disposable profile.
It starts guidance and pauses on Flight in the same frame before advancing
7,200 solver ticks. The steps above use Departure to arm guidance while
paused. The check computes the hull gap directly and records the map’s
drawn strings offscreen using the live forecast. It compares the flight
snapshot, coast samples, camera and keyboard focus across inspection.
A separate formatting check uses a detached gauge at 9,999 and 9,999.5 m.
Flight displays kilometres above 9,999 m. Map switches at 1,000 m.

On Linux, 58 headless checks passed. The native run passed the same 58
and saved four 1280 × 800 frames. Both headings, heights and units fit
at the pad and in ascent. The two images here are full-window captures.
The existing Map and flight suites passed 44 and 86 checks respectively.
The hover check compares the heading’s tooltip and accessibility text.
Physical input devices and screen reader output remain untested.

Run at the project root with Godot 4.7.2. The rendered check needs a display.

```sh
python3 -B tools/check.py --suite centre_altitude --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite centre_altitude --rendered --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite projection_ui --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite flightline --phase-timeout 0 --jobs 1
```

# 27 · Measure a close pass

Use the [orbital atlas](16-atlas.md) to find when your ship will be nearest to a body or another flight. The orbit plot shows the **shape** of each path. The pass chart follows both objects **at the same instant**. A crossing on the orbit plot can be harmless if the two ships reach it at different times.

## Follow one ship for three revolutions

1. Roll out **Spire** on Vela. Start **Guide to orbit**, pause and advance to about 420 s of flight. Confirm **Orbit established**.
2. Open **Map → Open atlas**. Choose **Vela** in the destination menu and enter **9100** seconds for **Span**.
3. Choose **Target → All passes**. Select **Nearest point**. Click the plot or use the arrow keys to visit other events. The up and down triangles distinguish farthest and nearest turns. Use **Prev** and **Next** or Page Up and Page Down to see later events.
4. Choose **Zoom to point** for a closer look. Change either end of the interval, or the time and range precision, then choose **Run scan**. **Full range** restores the whole forecast. Changing these settings leaves the orbit untouched.
5. Choose **Pin on atlas** to inspect that instant on the map. **Advance to pin** runs the entire sandbox forward. Choose **Atlas** or press Esc to go back without moving the pin.

![Spire completes three close passes above the reference sphere. The plot expands the small vertical variation.](assets/passes_orbit.png)

The plotted orbit varies by about 36 m in radius. The axis title gives the baseline subtracted for display. **Separation** measures centre to centre. **Altitude** subtracts Vela's reference radius of 1,600 km. The automated flight reached its first low point 1,930.468 s after the reading above. Its altitude of 149,971.985 m matched the predicted periapsis to within a millimetre in this simulation.

## Read the burns and change of gravity

At that low point, leave the atlas and save. Restore, open the atlas and choose **Skein**. Under **Transfer**, use **Find transfer window** with the 120 km target, then **Fly rehearsal**. Return to **Target → All passes**. The first prediction used an unpowered coast. This chart includes both measured firing intervals from the rehearsal.

![Departure ignition and cutoff, entrance into the Skein frame, then capture ignition and a close approach.](assets/passes_transfer.png)

Select **New frame** to inspect when the simulation starts following Skein's gravity. The requested body stays Skein even when the observation is still in the Vela frame. The closest point here is 420.005 km from Skein's centre and 120.005 km above its reference sphere. The minimum occurs during the second firing. Looking only at the two ends of that burn would miss it.

The time and range precision fields guide the search. Ephemeris and numerical uncertainty are separate. **Edge** marks the start or end of shared coverage. **Level** indicates a constant separation. An **Unresolved** interval may contain additional turns. Narrow the interval and rerun before relying on it. None of these readings account for a new steering input, terrain relief or the size of either vehicle. Reviewing a transfer leaves the command queue unchanged until you explicitly load and arm a plan.

## Compare two different flights

Return to the workshop without scheduling the transfer. Change **Site** to Skein. Roll out a second Spire, activate stage zero, enter **120 km**, start **Guide to orbit** and pause. Advance **2000.003125 s**. Save and restore. The second ship has spent about 2,000 seconds in flight while the first has been orbiting Vela for more than an hour.

Open the atlas from flight 02, choose **Flight 01** and enter **14000** for **Span**. Select **Target → All passes**. Both vehicles have the same name. The flight numbers distinguish them.

![Five close approaches across the Skein and Vela frames, with the last one selected.](assets/passes_pair.png)

In this run the analysis found five close approaches and four peaks. Separation at the nearest pass was 4,651.126 km. **Closing rate** fell to zero while **Relative speed** was still 2,361.565 m/s. The ships were passing each other sideways. A meeting for [docking](17-docking.md) also needs matching velocities.

The two launches have different fractions of a tick left over. The chart clips the analysis to their shared time. The [four-session journey](../tests/astrodynamics/pass_day.gd) advanced to the chosen pin, measured each position independently and carried the fractional times to the same clock reading. The simultaneous displacement differed from the prediction by about 0.09 mm. This compares two readings in the sandbox. It says nothing about the real-world accuracy of the assumed orbits.

## Reproduce the checks

```sh
python3 tools/check.py --suite pass_ui --phase-timeout 0
python3 tools/check.py --suite pass_day --phase-timeout 0
python3 tools/check.py --suite pass_day --rendered --phase-timeout 0
```

See the [observation and timing notes](proposals/flight-frames.md), [range calculation](proposals/relative-frames.md) and [display choices](proposals/pass-view.md) for the numerical assumptions and pending questions.

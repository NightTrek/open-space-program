# 22 · Compare departure windows and fly a selected route

A small change in launch time can make the difference between an affordable transfer and an empty tank. The atlas can price two different approaches to the same moving moon. The cheapest one can take longer. The quickest one can require more fuel than you have.

## Compare a grid

1. Roll out **Spire**. Use **Guide to orbit**, pause and advance to **T+420 s**. Check **Orbit established**.
2. Open **M → Open atlas → Transfer**, select **Skein** and keep the 120 km capture altitude. **Earliest delay** is the minimum wait before departure. Use zero for this example.
3. Choose **Compare**. The first grid samples the neighborhood of a suggested transfer. Columns vary the delay from the current orbit. Rows vary the coast from departure to entry into the moon's gravity. Both axes are in seconds. The numbers inside the cells are total Δv in metres per second.
4. Click **First arrival**, inspect the capture time and compare with **Lowest Δv**. A bullet means a second direction of travel also works at that time. Use **Other path** to compare its cost. An up arrow marks a path over the current stage budget. A dash means the search found no valid encounter for those times.
5. Choose **Refine grid** to try smaller intervals around the selected cell. Alternatively, enter the first delay, first coast and their step sizes, then choose **Search grid**. **Suggested** restores the starting region. Editing a time withdraws the previous result. Pressing **Esc** returns to the atlas without submitting a plan.

![A refined grid of 35 timing combinations, 66 viable transfer directions and the 1,147.97 m/s selection](assets/survey_grid.png)

**Reach sphere** and **Capture after** count from the current flight sample. The ship still has to fly from the gravity boundary to the low point. In this example the selected trip waits about 3,083 s, flies another 4,466 s to the boundary and captures about 9,014 s after the search started. A transfer with the shortest coast can still arrive later.

## Check actual engine performance

Choose **Show on atlas** to see the two estimated impulses. The live clock, propellant and pending burns remain unchanged. Choose **Fly rehearsal** to run a physical copy through steering, ignition and cutoff. **Max altitude error** shows how far the low or high point strays from the requested altitude, whichever is farther. **Velocity error** compares your velocity at cutoff with the velocity needed for a circular orbit. It includes differences in direction. A trial can reach a stable orbit and still show **Off target** when it falls outside the planner's existing precision goal. You can compare another route or accept the measured result.

- In Atlas, choose **Review 2 burns** to inspect departure and capture together, or press **N** to draft one burn at the pin. With **Review** focused, press **Enter** to open the planner. **Space** resumes flight and clears the proposal.
- In the planner, **Use both burns** replaces the pending schedule. **Arm schedule** hands it to the flight computer.
- Use **To next burn** and advance another **7.125 s**. Save while the engine is firing. Restore the flight, advance past the second burn and give the ship time to coast around the moon.

![The flown orbit around Skein after restarting the application during the departure burn](assets/survey_orbit.png)

The three-session [sandbox check](../tests/astrodynamics/survey_day.gd) follows this sequence. The rehearsal estimated 1,290.17 kg of propellant and an orbit of 120.129 × 120.147 km. The actual flight used the same propellant within 0.00001 kg and matched each estimated altitude within 1 m after another 4,500 s. The target was 120 km, so the high point still missed it by about 147 m. Agreement with the rehearsal and accuracy against the target are separate measurements.

## Model limits

This example covers an orbit around a parent and a transfer to its moon. You can also [compare three-burn routes between planets](25-interplanetary.md). **Find transfer window** also handles [departures and longer routes](16-atlas.md). The search tests the displayed timings, both transfer directions and the first encounter with each relevant body. It does not enumerate every possible orbit, solve continuous low-thrust flight or guarantee a global optimum. Changing the departure stage, active vehicle, time or target can invalidate a result.

Run the integrated trip with `python3 tools/check.py --suite survey_day --phase-timeout 0`. Add `--rendered` to capture the three views with a display. The numerical method, tuning and test cases are in [the review proposal](proposals/moving-transfers.md).

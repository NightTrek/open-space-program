# 25 · Plan an interplanetary flight from a parking orbit

The view from Vela shows why a burn toward another planet takes more than pointing at it. Spire has to leave a moving world, meet Orra where it will be months later and shed enough speed to stay there. A change of seconds at departure can change the cost of the whole trip.

## Select the three burns

1. Roll out the stock **Spire** on **Vela**, guide it to 150 km and pause. This example starts at T+420 s. Open **M → Open atlas**. Choose **Orra → Transfer** and leave the capture altitude at 120 km with zero earliest delay.
2. Choose **Compare**. The first arrival and lowest cost controls become available after the search finishes. While the grid is filling, you can cancel, change a field or return to the atlas. Every cell represents a departure delay and a coast time. A bullet means you can compare two directions through that cell.
3. For this flight, choose the fourth column in the bottom row. Leave **Correction** at 50% and select the prograde path. The estimate waits about 1,944,421 seconds to depart. The subsequent escape takes another 325,668 seconds. Only then does the 8,504,503-second coast to Orra start.
4. Choose **Show on atlas** to see the route. Choose **Fly rehearsal** to run a physical copy through steering, ignition and shutdown. Changing a time or displaying a plan never starts a burn on the actual vehicle.

![The timing comparison on Spire with a prograde transfer selected for Orra](assets/parking_compare.png)

### Read the times

**Depart after**, **Exit sphere**, **Reach sphere** and **Capture after** all count from the last solved vehicle tick. The second and third readings are the changes in the central body used for gravity. The row label gives the interval between them. The atlas and burn planner instead label commands in elapsed time since rollout.

**Correction** places a command inside the coast. At 50% it burns midway between the two gravity boundaries. Change it to 55% and choose **Search grid** to try a later correction. A new search computes all three impulses together. The impulse estimate can show a correction below 0.01 m/s. A physical flight can require a larger burn after accounting for the finite departure.

**Other path** reverses the sense of travel relative to the departure planet's orbit. A reversal can require more Δv than the entire stage has available. The arrow marks these estimates. You can inspect the geometry and compare alternatives before choosing one that your ship can fly.

## Compare the rehearsal and the flight

![The measured three-burn trajectory around the star, ending in capture at Orra](assets/parking_arrival.png)

The initial physical trial missed the requested altitude by 50.63 m. Trying half of the measured velocity correction at the same capture reduced the miss to 35.40 m and left a speed residual of 0.0051 m/s. The comparison uses the proposed engine cutoffs on copies of the same approach. The selected flight has one departure, one correction and one capture.

1. Choose **Review 3 burns**. Confirm that the planner shows the correction between escape and entry. **Use 3 burns** replaces the pending schedule. Choose **Arm schedule** when you’re ready to fly it.
2. Use **To next burn** and the time controls to advance through the long coasts. Watch the upper stage switch to the star's frame while the released booster stays in Vela's frame. Open **N** again to inspect the correction.
3. Save during the correction, restore and advance through the final cutoff. When **Maneuver complete** appears, switch to **M** and confirm the map is centred on Orra.

![Orra after all three live burns, a restart under power and a further 4,500 seconds in orbit](assets/parking_cruise_orbit.png)

The [four-session journey](../tests/astrodynamics/parking_day.gd) used 2,024.57 kg of propellant and finished at 119.965 × 119.980 km. After another 4,500 s of coasting, both orbit heights matched rehearsal within a metre. The initial comparison yielded 65 paths from 70 trials. Those results describe Spire at the stated epoch in this edition of the Vela system.

The search tests the displayed timings. It cannot guarantee the best possible route or a successful physical capture. **Find transfer window** still gives a single proposal. For a transfer to a moon see [the two-burn example](22-routes.md).

Run `python3 tools/check.py --suite parking_day --phase-timeout 0` for the flight, or `python3 tools/check.py --suite parking_ui --rendered --phase-timeout 0` for a return-route comparison from Orra. The [departure solver](proposals/parking-transfer.md), [timing grid](proposals/parking-survey.md) and [capture trials](proposals/capture-search.md) have separate review notes.

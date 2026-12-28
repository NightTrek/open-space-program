# 16 · Fly to Skein and back

Spire can leave Vela, enter orbit around its moon and fly home on one upper stage. The first transfer uses two burns. The first raises the far side of the orbit until the ship can meet Skein. The second slows the ship relative to the moon so it stays there.

## Start with a clean orbit

Roll out **Spire** from the vertical bay. Leave the target at **150 km**, choose **Guide to orbit**, then **Pause**. Enter **420** seconds and choose **Advance**. Check **Orbit established** and choose **Save**. If the clock ran between clicks, your window may differ slightly. The procedure works from the current orbit.

Press **M** and choose **Open atlas**. Switch to **Vela system** to see the moon. A label above the plot identifies the reference frame. The bright marker is your ship. Green traces the unpowered coast, amber shows a proposed or scheduled trajectory, and violet identifies other flights. Dashed portions pass behind the globe.

| To do this | Use |
| --- | --- |
| See the orbit from above or edge on | **Plane** or **Edge** |
| Move the view, rotate it or zoom in | Drag, right-drag or scroll |
| Examine another flight or world | Choose it in the target list, then **Focus** |
| Extend or shorten the prediction | Edit **Span** in seconds or hold Shift while scrolling |
| Inspect a future point | Click the curve, select an event or drag the ruler |
| [Inspect all close passes](27-passes.md) | Choose a body or flight, then **Target → All passes** |
| [Compare simultaneous gravity](29-gravity.md) | Choose a body, then **Gravity study**. A proposed departure supplies the initial coast. |
| [Aim for a flyby height](29-gravity.md#aim-for-a-particular-flyby) | In **Gravity study**, choose **Aim a flyby** to vary one velocity component and inspect the first pass. |
| Pin an exact time | Enter a **Delay** in seconds and press Enter |
| Return the cursor to the ship | **Now** |
| Recenter or return to flight | **F** to refit, **Esc** to leave |

Inspecting an event leaves the clock still. **Advance to pin** moves the entire range forward, including parked vehicles and released stages. Leave time to turn before ignition when placing a manual burn.

**Focus** changes the camera and leaves the active pilot in control. When a flight has no known system edition, the frame label identifies it by flight number and says **isolated**. You can inspect that flight on its own. Relative paths and plane crossings need a shared origin. During a transfer, **F** refits the view around the common parent of the route.

## Rehearse the trip

1. Select **Skein** as the target and open **Transfer**. Use **120 km** for capture altitude and **0 s** for earliest delay.
2. Choose **Find transfer window**. This first proposal treats each burn as an instantaneous change of velocity. Check where the ship crosses into the moon's gravity and where the second burn occurs.
3. Choose **Fly rehearsal**. The computer flies a separate copy of the hardware. Engine thrust, steering time and propellant draw can all move the arrival point. Compare the predicted low point, propellant and speed error with the first estimate.

![A rehearsed transfer around Vela with a close approach to Skein, the two burn times and the propellant budget](assets/atlas_finite.png)

4. Choose **Review 2 burns** to see departure and capture together. Compare the target altitude with the predicted low and high points. **Use both burns** replaces the pending schedule. You can still edit it or undo. **Arm schedule** gives the pilot control.
5. Choose **To next burn**. Advance another **7** seconds and open **Results** to see the velocity delivered so far. Try saving and restoring during the burn. **N** reopens the planner on the active flight.

![The burn planner showing the proposed capture, low and high points, thrust and schedule controls](assets/atlas_review.png)

## Recognize the encounter

After departure, return to **M → Open atlas**. Try the encounter marker and compare nearby times. The flight changes from Vela's frame to Skein's. The ship keeps its inertial motion while the coordinates, local speed and shape of the orbit change. The booster still travels about Vela. **Flights** lets you inspect it separately.

Advance to the capture burn and give the ship time to finish. In this example, advancing **4,500 s** past capture shows most of one orbit. Check **Maneuver complete**, a closed path, two burn receipts and a low point clear of the surface. The stock example reached a low point near **120.13 km** and a high point near **120.16 km**, using about **1,285 kg** of propellant on the outbound leg.

![The upper stage above Skein after the second burn, with the local orbit and remaining propellant visible](assets/atlas_skein_flight.png)

To come home, open the atlas from Skein, target **Vela** and repeat the transfer at **120 km**. The return engine has less mass to accelerate. The escape burn frees the ship from Skein and the capture burn leaves it in a parking orbit above Vela's atmosphere. **Flights** shows the two frame changes and the four completed maneuvers.

## Try a different planet

Start again from Spire's initial Vela orbit and choose **Orra**. Fit **All worlds**. The route has a third command between departure and arrival. This correction happens in the star's frame. Compare the times on the atlas with the planner and choose **Use 3 burns**, then **Arm schedule**. Use the planner's time controls to advance through the long coasts. An unarmed proposal supplies no thrust.

![A three-burn route from Vela to Orra with departure, correction and capture times in the atlas](assets/cruise_finite.png)

At Orra, compare the measured altitude with the rehearsal, open the local map and choose **Save**. The stock example arrives approximately 125 days after launch. A different departure orbit or date changes the geometry and cost.

![The arriving spacecraft in the flight camera above Orra](assets/cruise_planet.png)

## What the simulation models

Vela, Skein and Orra belong to a fictional system. Their centers follow circular coplanar paths. A spacecraft follows one central gravity field at a time. The crossing solver translates position and velocity at a common instant. It approximates the change of acceleration at a sphere of influence. Drag and thrust are integrated in flight. A free-coast prediction through an atmosphere becomes unreliable after entry.

The [model notes](proposals/astrodynamics.md) give the equations, coordinate system and assumptions. The [Skein round trip](../tests/atlas_day.gd) and [Orra journey](../tests/cruise_day.gd) demonstrate the controls through separate launches of the production sandbox, including saves made during engine operation.

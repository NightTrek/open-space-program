# 20 · Bring Courier home

**Courier** carries a Bunk capsule on the same propulsion stack as Spire. The capsule saves 347 kg at liftoff. That difference leaves the upper stage enough fuel to depart from Skein after landing and reach orbit around Vela again. This example uses the gravity of Vela and its moon, atmospheric drag at launch and the propellant in the vehicle.

## Try a bearing

In the vertical bay choose **Library → Courier**. Look for seven installed parts, a launch mass of 29,931 kg and 25,700 kg of propellant. Choose **Save design → Roll out**. Open **Departure** with **H**.

Click the compass or enter a bearing clockwise from north. At the equator, **E 90°** gives a prograde orbit, **W 270°** gives a retrograde orbit and **N 0°** gives a polar orbit. At other latitudes the launch site also affects the inclination. The reference values change as you edit. They describe the requested orbit. The left column shows what the vehicle is actually doing.

![Changing the launch bearing on the pad to 30° gives a reference inclination of 60°](assets/departure_heading.png)

An ideal transfer assumes two instantaneous changes of velocity. The real pilot spends time pointing and accelerating. A rotating surface contributes velocity before the engine starts. Actual fuel use includes the propellant spent by stages that are no longer attached.

## Fly out and land

1. Close **Departure** with **H**. Keep the 150 km target on the flight deck. Choose **Guide to orbit**, pause and advance 420 seconds. Confirm a stable orbit and save.
2. Follow [the transfer to Skein](16-atlas.md) with Courier. Select **120 km** for capture. Rehearse, load both burns and arm them. Advance through capture. In the test flight both apses were close to 120.14 km and 1,943 kg remained.
3. Open **Descent** with **L**. Choose **Secure on contact**. For the example leave the landing point free and keep the suggested departure delay. Choose **Rehearse → Use burns → Arm → To contact**. Advance three more seconds. Confirm the vehicle is secure and save. For a different arrival, review the [landing guide](18-landing.md) before committing to a site.

## Launch again

1. On the surface of Skein, open **Departure**. Enter **120 km** and **90°**. Check the stage budget. The test vehicle retained 1,085.91 kg. A trip back needs more than enough speed for the first orbit.
2. Press **Guide to orbit**. The restrained craft stays still while the clock is paused. You can still select **Manual control** to disarm it. Start the clock or use **Advance s** to launch.
3. For the tested flight, advance 33 seconds in total to reach the unpowered coast. Choose **To insertion** and advance another 14 seconds. The propulsion budget at the end of the burn should be around 1,445 m/s. Check both measured apses and the **Orbit established** message.

![Courier after the second launch, in a 120.01 km orbit around Skein](assets/courier_insertion.png)

## Return to Vela

Choose **H → M → Open atlas**. Select **Vela**, set **150 km** as the capture altitude and choose **Find transfer window → Fly rehearsal**. Compare the required speed with the remaining budget. Review the two burns, load the pair and arm the schedule. Advance until both receipts appear.

The recorded return settled between **150.324 km and 150.328 km**, with **39.42 kg** of propellant left. The flight retained its orbit for another full revolution. A different launch time, heading or landing point can change both timing and cost. Restoring a saved surface checkpoint lets you try another departure.

## Optional atmospheric recovery

After one full revolution in the return orbit, start a burn 30 seconds ahead of the ship’s current time. Enter **−68 m/s** in the forward field and leave the other two components at zero. Arm and advance 70 seconds. Check that the periapsis has dropped inside Vela’s atmosphere. Click **Secure** to arm capture on contact.

Use **H** to monitor altitude and advance through entry. Courier can skip back up and descend a second time. Return to the flight deck to check Mach and vertical speed. In this example the pilot opened the **Chute** on a subsonic descent near 770 m. A timer alone can mistake the first atmospheric pass for the final approach.

![The physical upper stage descending under its Veil canopy](assets/courier_canopy.png)

The ship slowed from 72.22 m/s at deployment to 6.36 m/s under canopy. Contact came at **6.09 m/s**, with **11.45 kg** of propellant left. Check for **Secured**, then choose **Cut chute**. Saving here preserves the previous orbital checkpoint as a backup if that was your last save. The game records heat and load measurements. This trial establishes no thermal or structural survival rating.

The [six-process regression](../tests/relaunch/day.gd) follows the same hardware through seven scheduled burns and reloads the ship under thrust. A [seventh session](../tests/relaunch/recovery.gd) exercises the eighth burn, entry, landing and both save slots. The [guidance notes](proposals/relaunch.md) cover the steering law, numerical assumptions and limits of this example.

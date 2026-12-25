# Bring two spacecraft together

Start from the vertical bay. Roll out any design and choose **Flights → Practice docking**. You can try the kit even if your own rocket has no docking collar. The preview pauses every flight. **Range** cancels the setup.

![Plover and Beacon House facing each other at the start of the exercise](assets/docking_pairing.png)

## First contact

1. Leave the two drop-downs on **Plover** and **Beacon House**. The chaser, Plover, has eight jets and 283 kg of monopropellant. Beacon House has a collar at each end. Use its forward collar, part 2. Keep the 200 km altitude, 40 m gap and active jets.
2. Select **Create two flights**. Both appear in the same range as your launch. Press **G** for **Guide in**, enter `5` seconds and choose **Advance**. Your launch and the two new flights all advance five seconds.
3. Try **Port** or press **C**. Use **Instruments** to compare the position of the receiving port and the direction you are drifting. **Save** here if you want to fly the last metres yourself later.
4. Advance another `13` seconds. With the default kit the collars should lock. Switch to **Exterior**, drag to orbit the joint and scroll to see the latch. Read the contact speed, compression and lost energy.
5. Press **Release**, then advance `8` seconds. The separation spring pushes both vehicles. A negative closure means the gap is opening. Choose **Range → Flights → End approach** for separate flight.

![The joined pair after contact. The pilot sees a measured compression and release control](assets/docking_locked.png)

## Fly the last few metres

Restore your checkpoint and choose **Flights → Open docking** from either participant. The chaser still has some speed. Try **Brake** first and advance a short interval. Compare the axial gap with **Stop**. Stop is the ideal distance to cancel the current closing speed with the available reverse thrust. The jets take time to open. Leave room for that delay.

| Readout or control | What to do with it |
| --- | --- |
| Face distance | This includes lateral error. The axial gap can be zero while the two faces still miss. |
| Right and up | These offsets use the receiving collar's axes. In the port sight, steer the amber index toward the green circumference. |
| Tilt and roll | Compare the alignment of the two faces. Use the arrows for pitch and yaw and **Q** and **E** for roll. |
| Translate | **A/D** move left and right, **W/S** up and down, **R/F** in and out along the chaser's axis. |
| Hold and retreat | Enter a desired gap in metres, then command the pilot. Use **Guide in** to try another approach. |

During play a held key applies an input. While paused you can also click a control to leave it set for the next step. Clear it when the pulse is finished. **Clear commands** releases all manual inputs. The nozzles still take time to spin down.

## Use two existing flights

**Flights → Pair flights** shows the separation between real launches. Pick two ships with exposed collars. Switch to the opposite receiver face and check how the approach direction changes. A stowed or disconnected jet cannot supply the same force as a working one. If you have very little propellant, put a better equipped vehicle in the chaser role instead.

**Take control of both** hands both pilots over and cuts controllable thrust. The vehicles retain their orbits and velocities. An ignited solid motor keeps burning. For a distant target, first use the [maneuver planner](14-maneuvers.md) to bring the orbits and arrival velocities close together. A long coast in approach mode can take more computation than independent orbital flight.

The coupled motion model measures contact at the selected faces. It can miss, rebound or lock. While locked the two bodies move about a common mass centre. The current model omits collisions between other parts of the hulls, structural damage and plumbing across a joint. Releasing the joint leaves both pilots in the same approach until you end it.

For the force model and test cases see [contact mechanics](proposals/berthing.md), [range clock and saves](proposals/coupled-range.md), [camera and controls](proposals/berthing-ui.md) and [the sandbox journey](proposals/docking-day.md).

# 21 · Steer by a heading or another vehicle

Press **T** in flight or click **Attitude** above the horizon. The white centre mark is your nose. The mint diamond is the desired direction, the amber ring follows velocity and the blue pointer marks local up. A chevron at the rim means the direction lies behind you.

The heading buttons show a preview. The current controller keeps flying until you choose **Engage** or **Apply**. Read the owner at the top before handing over control.

| Select | The nose will try to follow |
| --- | --- |
| Hold | Your orientation in inertial space at engagement |
| Prograde / Retrograde | The direction of motion about the current gravity centre or its opposite |
| Radial out / Radial in | Away from or toward that centre |
| Normal / Anti-normal | Either perpendicular to the instantaneous orbital plane |
| Target | The line from your centre of mass to the chosen flight |

Tracking keeps the other vehicle in sight. For a rendezvous, use the [approach planner](17-docking.md). To change orbital speed, [plan a burn](14-maneuvers.md).

## Try a turn with steering jets

1. Roll out Spire and leave it paused. Open **Flights → Practice docking → Create two flights**. The two practice vehicles are physical spacecraft in orbit.
2. Return to flight and select **Flights → End approach**. Both craft remain in space. Check that you are flying **Plover**, flight 02.
3. Press **T**. Select **Retrograde**. Leave roll locked and enter **21.5°**. Turn **Jet steering** on. Choose **Engage retrograde**, enter **0.41** in the seconds field and choose **Advance**. Inspect the remaining angle and torque bars.
4. Save, restart and restore. Press **T**, select **Target** and choose **03 / Beacon House**. Click **Roll locked** to switch to free roll. Select **Apply target** and advance **8.125** seconds.
5. Press **T** to return to the exterior view. **Take manual control** releases the controller. Moving the stick or applying damping also hands control back. Throttling alone leaves heading control engaged.

![Plover turning toward retrograde with limited torque](assets/aim_current.png)

Plover begins 174.80° from retrograde. After 0.41 seconds its nose is still 170.26° away and it has burned 0.1471 kg. The amber demand exceeds the available torque. A large motor can accelerate the craft without being able to turn it around every axis.

![Plover pointing at Beacon House with the target at the centre of the instrument](assets/aim_target.png)

In the second leg the indicated error falls from 7.72° to 0.00° and the meter shows another 0.2438 kg used. The display rounds to hundredths of a degree. Reloading preserves the launch number, heading, roll setting, jet demands and fuel accounting. Flight numbers may differ in an existing workshop.

## What supplies the torque

- Reaction wheels store angular momentum. A full rotor can still brake or reverse.
- Gimbals need thrust and a lever arm. A centred single nozzle cannot create axial roll.
- Independent jet steering pulses already activated monopropellant outlets. Uneven thrust can translate the ship. The meter includes all fuel used while the heading was active.
- Requested, available and commanded torque describe the next control interval. Simultaneous demands share hardware. [Sensor loads](19-loads.md) show how the physical assembly responds.

An undefined direction, such as a disappearing target, releases steering. Stage separation can change which axes are available. Follow a separated body to inspect it. Return to the primary to issue heading commands. A locked docking joint needs to be released in **Flights** before independent steering is possible.

## Reproduce the checks

```sh
python3 tools/check.py --suite attitude_range --phase-timeout 0
python3 tools/check.py --suite attitude_day --phase-timeout 0
python3 tools/check.py --suite attitude_day --rendered --phase-timeout 0
```

The three-process journey checks the displayed angle from the physical nose and sightline, compares full saved state, exercises the flight and departure controls and returns to manual damping. The [engineering note](proposals/attitude.md) covers the hardware model and limitations.

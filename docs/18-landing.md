# 18 · Pick a landing site on Skein

Spire can land on Skein using the same upper stage that brought it from Vela. The important decision is where to spend the remaining fuel. Aiming farther to one side changes the release burn, which changes where the vehicle needs to brake.

## Read the ground track

Fly [the outbound leg to Skein](16-atlas.md) with the default 120 km target. Wait for capture to finish. In the range, pause the flight, choose **Save**, then open **Descent** with **L**. Confirm that the top bar shows **Skein** and your ship.

- **Hull clearance** measures from the lowest installed hardware to a smooth reference sphere. **Centre altitude** measures from the mass centre. The two values can differ by several metres on the ground.
- **Vertical** and **Horizontal** use the moving surface. A negative vertical speed indicates descent. The orbital speed you see on the map includes the planet's rotation.
- The **Coast** track estimates where the ship will go with power off. The **Burns** track shows an isolated rehearsal with working engines. The coast estimate ignores drag and future burns. The terrain is currently visual. Neither line predicts an impact with an individual hill or crater.

Choose a point on the survey. Use the wheel to zoom, **Fit** to recenter and **North up** to switch to a view aligned with the ground track. You can also enter latitude and longitude and choose **Set site**. North and east are positive. Choose **Mark here** to place a point directly under the ship.

![A marked site to one side of Spire’s ground track, with the three proposed burns and measured miss](assets/descent_target.png)

## Compare two approaches

1. Leave a mark on the map and choose **Free site → Rehearse**. The planner selects its own destination. It still reports how far the first touch would be from your mark. Nothing has fired.
2. Keep the same mark and delay. Choose **Aim at site → Rehearse**. Compare the miss, cross-range error, horizontal speed, vertical speed and fuel. A small miss alone says little about the force of contact.
3. If the mark is hard to reach, try a different release time or choose a closer site. A failed trial describes this maneuver. The planner searches one departure and the active stage. It does not search every future orbit or stage sequence.
4. Choose **Use burns** to accept the draft. An existing schedule changes the button to **Replace burns**. Press **N** to inspect individual burns in the planner, or **Arm** to give the ship's burn controller the schedule. Time stays paused until you advance.
5. For a continuous landing, choose **To contact**. To inspect the sequence, use **To next burn**, enter seconds and choose **Advance s**. The first burn lowers the orbit. A longer burn slows the fall. The last adjusts the remaining motion before first contact.

![Spire under power during the long braking burn, with the current coast and the chosen site](assets/descent_braking.png)

## Touchdown and recovery

For a restrained landing, choose **Secure on contact** before rehearsal and arming. This option applies the vehicle restraint after measured contact and engine cutoff. With the restraint off, the ship can roll or tip after touching down. **Peak impact** is the largest normal contact speed recorded to date. Look at horizontal speed as well.

**Save** preserves the actual running burn, propellant and hardware. **Restore** returns paused. Reopen **Descent** and use **To next burn** or **Advance s** to continue. The editable mark and the unsaved rehearsal belong to the display. They disappear on a new session. The pilot continues to own the accepted schedule even when the comparison is gone.

For a manual landing, **Z** requests full power and **X** cuts it. **W/S**, **A/D** and **Q/E** control pitch, roll and yaw. **G** operates landing gear. A manual command takes over from automatic guidance. The braking estimates assume an immediate turn, full available thrust and constant gravity. Real actuators need time. The rehearsal measures actual response.

The [surface guidance notes](proposals/descent.md) describe the airless descent model, approximations and checks. Run `python3 tools/check.py --suite descent_day --phase-timeout 0` for the flight from rollout to capture, targeting, powered descent, save and recovery.

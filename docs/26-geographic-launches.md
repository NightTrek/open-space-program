# Choose a launch point and fly a polar orbit

Open **Site** in either assembly bay. [Pick a world](24-launch-sites.md), reopen **Site** and choose **Edit launch point**. Click the map or enter latitude and longitude in degrees. Click the compass or enter the bearing directly. **Apply point** sets the location for the next rollout. **Cancel** preserves the previous choice. **Reference pad** fills in the original values and waits for you to apply them.

![Swift in the aircraft bay with a northeasterly runway selected near the date line](assets/geographic_bay.png)

- North latitude and east longitude are positive. Negative longitude means west. The two edges of the map meet. At either pole the compass uses the prime meridian as its reference.
- Bearing increases clockwise from north. East is 90°. An aircraft starts nose forward along the runway. A rocket stands upright and uses the bearing for its default flight plane. Select **Departure** or press **H** to preview or override it.
- Changing the next pad leaves every flight where it was. A returning aircraft still uses its own runway. The active flight and the pending placement both survive a checkpoint.
- Each world starts at the equator, longitude zero, bearing east. Switching worlds restores the reference point for the new world. A craft launched earlier keeps the site of its own rollout.

## Return to a runway near the date line

This example uses three vehicles in the same Vela sandbox. The first rocket provides a visible clock and stays on its original pad. A separate aircraft flies a circuit while you prepare the next rocket.

1. Choose **Roll out** for the initial Spire, then **Secure**. Advance by `751.25` seconds. Return to **Assembly → Aircraft bay** and leave Swift selected.
2. Open **Site → Edit launch point**. Enter latitude `41.6`, longitude `179.987` and bearing `37`. Choose **Apply point**, then **Save**.
3. After restoring, return to **Assembly** and roll out Swift. Press **R**. The strip bearing should read 037°. The plane starts 76 m beyond its threshold.
4. Choose **Circuit**, **Activate stage 0**, then **Engage circuit**. Advance by `5` seconds to see the takeoff roll. Advance another `55.03125` seconds. The aircraft should be banking.
5. Press **R** to return to the exterior view. Open **Assembly → Vertical bay**. Set the next latitude to `90` and the bearing to `271`. The point resolves to longitude zero. **Apply point** and **Save** without rolling out.
6. Restore and press **R**. Choose **Pattern**, then advance by `69.96875` seconds. The plane turns downwind for the original runway. Advance another `150` seconds to approach, then `42` seconds to roll out and `10` seconds to stop. See the [complete circuit](23-aircraft.md) for manual checks.

![The aircraft on the downwind leg after restoring a turn. The runway retains the original heading](assets/geographic_return.png)

In the recorded test, the wheels touched down at about 1.61 m/s inward speed. Swift stopped 565.13 m along the runway and used 23.31 kg of fuel. Its brakes held it before any restraint was applied.

## Launch at the pole

1. Return to the exterior, choose **Cut** to stop the engine completely, then **Secure**. Open **Assembly**. The pending location should still be the pole. Roll out Spire.
2. Press **H**. Verify the proposed 271° heading and 150 km target. Try **East** to reverse the sense of travel through almost the same plane. This changes only the preview. **Guide to orbit** arms that selected direction. **Manual control** releases it.

![A launch plane through the geographic pole on the departure display](assets/geographic_heading.png)

3. Back on the range, choose **Guide to orbit**. This command uses the actual pad bearing. Pause and advance the climb. You can save while the booster is firing, close the game, restore and keep flying.
4. Press **M** at orbit. At a pole every initially horizontal heading lies in a polar plane. Check the inclination and the direction of travel. Switch between the three flights to find the original rocket, the parked plane and the new orbiter.

![The live map after a guided 90 degree inclination launch](assets/geographic_orbit.png)

The fresh-process test paused at 25.03125 s under thrust and inspected the map at flight time 420 s. Spire reached 149.972 × 150.008 km at 90° inclination with 2,920.65 kg left. The other two vehicles remained secured. These figures describe this ship and test run.

## What the simulation measures

The surface frame and the rolling or flying hardware share an epoch. The stock Vela catalog in this edition has no spin on its launch worlds. Separate tilted and rotating test environments check the changing inertial position and inherited velocity. The flight model uses a spherical contact surface. The launch tower, runway paint and surrounding scenery are visual references. The placement map is schematic and supplies no terrain clearance, local weather or collision model.

Run `python3 tools/check.py --rendered --suite pad_day --phase-timeout 0` for the [five-session journey](../tests/flightline/pad_day.gd). The [review record](constraint-review.md) links the proposed conventions for the [editor](proposals/pad-editor.md), [surface frame](proposals/pad-kinematics.md), [saved placement](proposals/pad-records.md), [runway guidance](proposals/runway-bearing.md), [rocket guidance](proposals/rocket-pad.md) and [visible structures](proposals/pad-hardware.md).

# Ask Oriel for a bearing

Oriel is a survey pilot in Vela’s Coast Cooperative. A travelling brass index on the pilot's instrument points toward a place on the surface. Ask for the direction back to your launch site, or mark a point below the spacecraft and watch it recede as you fly.

![Oriel and the north-up instrument show a mark 3.0 km away on a bearing of 222 degrees. Swift is tracking east.](assets/oriel_bearing.png)

## Read the instrument

In flight or on the **M** map, press **I** outside a text field. In the detailed **F3** view you can also choose **Oriel / Track I**. Oriel opens **Home bearing** and pauses the range. **Back to flight**, **Escape** and **I** leave it paused. Use **Tab** or **Shift+Tab** to move between controls.

- **Ground speed** on the right shows how fast the vehicle moves horizontally over the rotating surface, in metres per second. **Climb** shows how fast it rises or falls.
- **Ground track** is the direction the selected vehicle is moving over the rotating surface. Follow the solid arrow. A bank, a skid or a crosswind can put the nose elsewhere.
- **True bearing** is the direction to the selected point. Follow the hollow diamond. North is 000°, east is 090°. Both directions are measured clockwise from true north.
- **Surface arc** is the shortest distance over the reference sphere. An aircraft directly above the target can be hundreds of metres high with a surface distance of zero.
- **Along track** and **Cross track** resolve that arc along your present track and to its right. These readings describe the target relative to the vehicle. They do not predict your landing point.
- A dash means there is no unique reading. You may be stationary, over the target or exactly opposite it. If there is no ground launch, for example in a docking exercise, try **Mark here**.

**Watch in flight** shows the bearing, surface distance and ground track on the flight strip. Choose **1×** to fly or use **Advance** in the detailed panel. The controller named at the top of the instrument keeps its job. Oriel reports the direction without firing an engine, turning the vehicle or changing the route.

![Swift banks, with Oriel's live mark, range and track on the flight strip.](assets/oriel_watch.png)

## Try a coastal circuit

1. Start a fresh sandbox and open **Aircraft bay**. With Swift selected, choose **Vela → Edit launch point**. Enter latitude `0.01`, longitude `-0.03` and bearing `37`. Choose **Apply point** and **Roll out**.
2. Press **R**, select **Circuit**, then choose **Activate stage 0** and **Engage circuit**. Press **R** again to return to the compact view. Press **F3** for the detailed panel. Stay paused and use **Advance** to fly `12.03125` seconds.
3. Press **I**. Choose **Mark here → Watch in flight**. Advance another `48` seconds. Swift has crossed the prime meridian and is turning. Press **I** again. Look for a ground speed of 64.8 m/s and a track of 089°. The mark is behind and to the right, 3.0 km away at 222°.
4. Choose **Stop watch**. The mark stays selected. Choose **Use launch point**. The distance now reads 3.4 km. Choose **Watch in flight** and advance another `29` seconds.
5. On the downwind leg, press **C** twice to switch from Chase through Broadside to Pilot. Check the strip for a track of 192° and home at 251°, 3.4 km away. Follow the [circuit guide](23-aircraft.md) to return to the runway.

![An instrument view from Swift on the downwind leg. The strip shows the direction home and the track over the ground.](assets/oriel_return.png)

A mark lasts for the current flight view. Leaving the range, switching craft or pieces, changing the reference body or loading a checkpoint clears the mark and watch. Selecting a different pad in the assembly bay never relocates an existing flight. A failed restore leaves the live watch alone.

The sight uses the latest solved position. Hover over the clock to see the solved time and the fraction still waiting for a physics tick. Neither the sight nor the watch estimates terrain clearance, visibility or the fuel needed to reach the point.

[Player controls](../README.md#start-playing) · [Launch coordinates](26-geographic-launches.md) · [How the sight is checked](proposals/home-bearing.md)

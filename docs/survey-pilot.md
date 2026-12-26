# Ask Oriel for a bearing

Oriel is a survey pilot in Vela’s Coast Cooperative. A travelling brass index on the pilot's instrument points toward a place on the surface. Ask for the direction back to your launch site, or mark a point below the spacecraft and watch it recede as you fly.

![Oriel and the north-up instrument show a mark 3.0 km away on a bearing of 222 degrees. Swift is tracking east.](assets/oriel_bearing.png)

## Read the instrument

On the flight deck or map choose **Oriel / Bearing** or press **I**. This pauses the range. **Back to flight**, **Escape** and **I** leave it paused. Use **Tab** or **Shift+Tab** to move between controls.

- **Ground track** is the direction the selected vehicle is moving over the rotating surface. Follow the solid arrow. A bank, a skid or a crosswind can put the nose elsewhere.
- **True bearing** is the direction to the selected point. Follow the hollow diamond. North is 000°, east is 090°. Both directions are measured clockwise from true north.
- **Surface arc** is the shortest distance over the reference sphere. An aircraft directly above the target can be hundreds of metres high with a surface distance of zero.
- **Along track** and **Cross track** resolve that arc along your present track and to its right. These readings describe the target relative to the vehicle. They do not predict your landing point.
- A dash means there is no unique reading. You may be stationary, over the target or exactly opposite it. If there is no ground launch, for example in a docking exercise, try **Mark here**.

**Watch in flight** puts Oriel’s readings on the flight strip. Choose **1×** or **Advance** to fly. The controller named at the top of the instrument keeps its job. Oriel reports the direction without firing an engine, turning the vehicle or changing the route.

![Swift banks, with Oriel's live mark, range and track on the flight strip.](assets/oriel_watch.png)

## Try a coastal circuit

1. Start a fresh sandbox. In **Aircraft bay** select Swift. Open **Site → Edit launch point** on Vela. Enter latitude `0.01`, longitude `-0.03` and bearing `37`. Choose **Apply point** and **Roll out**.
2. Press **R**, select **Circuit**, **Activate stage** and **Engage circuit**. Press **R** again. Keep the clock paused and **Advance** by `12.03125` seconds.
3. Press **I**. Choose **Mark here → Watch in flight**. Advance another `48` seconds. Swift has crossed the prime meridian and is turning. Press **I**. The ground track is about 089° while the mark is behind and to the right, 3.03 km away at 222°.
4. Choose **Stop watch**. The point is still selected. Choose **Use launch point** to compare the original strip, now about 3.39 km away. Choose **Watch in flight** and advance another `29` seconds.
5. On the downwind leg, switch cameras to the cockpit. Look for a track of about 192° and home at 251°, roughly 3.39 km away. Follow the [circuit guide](23-aircraft.md) to return to the runway.

![An instrument view from Swift on the downwind leg. The strip shows the direction home and the track over the ground.](assets/oriel_return.png)

A mark lasts for the current flight view. Leaving the range, switching craft or pieces, changing the reference body or loading a checkpoint clears the mark and watch. Selecting a different pad in the assembly bay never relocates an existing flight. A failed restore leaves the live watch alone.

The sight uses the latest solved position. Hover over the clock to see the solved time and the fraction still waiting for a physics tick. Neither the sight nor the watch estimates terrain clearance, visibility or the fuel needed to reach the point.

[Player controls](../README.md#start-playing) · [Launch coordinates](26-geographic-launches.md) · [How the sight is checked](proposals/home-bearing.md)

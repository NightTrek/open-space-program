# 13 · Build a rocket, then fly a research jet

The vertical bay and aircraft bay use a common hardware catalog and the same three-dimensional flight model. This range has its own clock. A three-day coast here will leave paid deliveries, expedition crews and warehouse stocks untouched. The campaign still operates its own fleet through **Shipyard** and **Flight**.

## A first orbit

1. On the Program page, choose **Vertical bay**. A new workshop opens on Spire, a two-stage launcher. For a fresh example later, choose **Library → Spire**. The bright connector labels belong to the selected part. Drag the background to rotate and use the wheel to zoom.
2. Select the lower Cask tank. Open **Adjust**, set **Fuel fill** to 90 and choose **Apply changes**. Name the vehicle Caldera. Choose **Save design** to file this version. **Flight estimates** lists the starting mass, thrust, first cutoff and ideal velocity change of each event. Close the estimate.
3. Choose **Roll out**. The range starts paused. Leave the orbital target at 150 km and choose **Guide to orbit**. At the bottom of the screen, choose **Pause**, enter 15 seconds and choose **Advance**. Inspect the climb rate, thrust and falling fuel mass.
4. Save the flight with **Save** in the top bar. Advance by 205 more seconds. Open **Flights**, select the detached stage, and inspect its trajectory. The primary vehicle is still flying under guidance. Advance another 165 seconds, then select **Primary**.
5. Check both apsides. The expected result with this example is close to 150 km. Open **Map** to inspect the orbit. Click a point on the prediction and change the camera for the ground track. The prediction assumes a coast under gravity. Throttle, drag or contact can change the result.

![A two-stage rocket with its Cask tank selected in the vertical bay](assets/engineering_design.png)

![Caldera in orbit, with the ascent computer reporting both apsides near 150 km](assets/engineering_orbit.png)

## Build from a blank bench

Choose **Library → Vertical rocket**. Search `pod` and select the Wayfinder command pod. Choose **Place first part**. Select a Drum tank and use **Below → Attach part**. Attach a Kite engine beneath it. The resulting vehicle has a 7,200 kg launch mass. Try the **Dart** example to add a canopy for the return.

Select the tank again and search `sprit`. Choose **Side → Mirror**. The ghosts show what will move. Choose **Attach** to install the pair. **Adjust** changes all linked parts until **Unlink** is selected. Try a partial fill on one side and compare the centre of mass and thrust moment. Use **Undo** to recover the previous layout.

A drag from the catalog to a labelled connector commits the placement. Dropping on a hull uses the local hit point and normal. For a fine adjustment, choose **Surface**, click the hull and change gap or twist before committing. The **Stages** panel controls firing order. The smallest enabled event number fires first. Multiple ignition and separation actions can share an event.

| While building | Action |
| --- | --- |
| Drag, right-drag, wheel | Orbit, pan, zoom |
| Click a part or connector | Select a part or mount |
| F or double-click the view | Fit the vehicle |
| Ctrl/Cmd + Z | Undo |
| Ctrl/Cmd + Shift + Z or Ctrl/Cmd + Y | Redo |
| Escape | Close a dialog or discard a pending pattern |

## Lift off from the runway

Open **Program → Aircraft bay**. Choose **Library → Swift** if the bay already contains a different design. Roll out, enable **Damp**, select **Full** and activate **Stage 0**. Advance by eight seconds. With the default research jet the airspeed should exceed 40 m/s. Set the interval to two seconds, press Enter to leave the field, hold **W** while advancing, then release it. Check vertical speed, retract the landing gear with **G**, and trim the pitch. Use **C** to inspect the bank from outside or fly through the pilot sight.

![Swift selected in the horizontal aircraft bay](assets/engineering_hangar.png)

![Swift climbing above the runway after rotation](assets/engineering_flight.png)

| In Test flights | Action |
| --- | --- |
| W / S | Raise or lower the nose |
| A / D | Roll left or right |
| Q / E | Yaw left or right |
| Z / X | Request full or zero throttle |
| Enter | Trigger the next event |
| G / B / F | Toggle gear, wheel braking or flaps |
| P | Request canopy deployment or cut the canopy |
| Space | Pause or resume at normal speed |
| C / M | Cycle cameras or toggle the trajectory view |

Drag the sliders for persistent trim and press **Centre** to neutralize the axes. Steering manually takes control from the computer. **Sensors** reads part loads and temperatures. **Flights → Copy to assembly bay** opens a new editable design while the original continues to exist in the range.

## Save and resume

**Save design** files a blueprint in the current session. **Save** from either bay or Test flights writes the workbench, library, pinned parts, flights, detached bodies and guidance to disk. After restarting, enter a bay and choose **Restore**. To recover the previous valid range checkpoint, open **Library → Load prior save**.

The Program desk and the training scenario each have their own save. Returning to a bay from Program resumes the most recently used design in that orientation. The two buttons inside the workshop reorient the current design instead.

## What the simulation covers

The solver integrates translation, attitude, angular rates and actual propellant draw. Changing the hardware changes mass distribution, moment arms, propulsion, drag, lift, contact forces and available control authority. A separated stage becomes its own physical body. The camera, predicted orbit and structural overlays read these measurements. Catalog ratings can also describe hardware for systems still under development. The example flight does not pay credits, consume a warehouse item or earn research.

The engineering range currently uses a smooth spherical contact surface. Visible hills, the pier and the launch tower do not collide with vehicles. Bodies are integrated independently. Heating and loading are measurements, and no stress threshold automatically destroys a design. The guidance computer is tuned for eastbound launchers. Aircraft and unusual assemblies may require manual control. See the [open review record](constraint-review.md) for the corresponding model choices.

## Reproduce the journey

```sh
python3 tools/check.py --suite mount_input
python3 tools/check.py --suite guided_flight
python3 tools/check.py --suite hangar_day
python3 tools/check.py --suite hangar_day --rendered
```

The last journey opens the shipping game in six processes with a shared temporary profile. It edits Caldera, restarts in a powered climb, follows the released stage, checks the achieved orbit, launches Swift and opens both flights again. It finishes by filing a copy, recovering the previous checkpoint and checking the unaffected campaign.

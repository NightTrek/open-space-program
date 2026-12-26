# 13 · Build a rocket, then fly a research jet

The vertical and aircraft bays share a hardware catalog, a library and one physical flight range. The game starts directly in the vertical bay. To skip construction and try a working example, choose **Library → Spire** and go to [the launch sequence](#launch-and-fly-to-orbit).

## Build from a blank bench

Choose **New rocket** and type **Caldera** into the name field. Search by name in the catalog. For an ordinary attachment, select the part in the catalog, choose **Below** and press **Attach part**. Each new part becomes the selection. The stage number stays in the field until you change it.

| Order | Search | Where it goes | Stage field |
| --- | --- | --- | --- |
| 1 | Wayfinder | Select the command pod and choose **Place first part** | 0 |
| 2 | Veil 400 | Drag this canopy from the catalog to the pod's **Top** connector | 0 |
| 3 | Drum | Use the left arrow in **Assembly** to select the pod again. Attach the tank below it | 0 |
| 4 | Kite | Fit this upper engine below Drum | 1 |
| 5 | Fallow 160 | Fit the separator below Kite | 1 |
| 6 | Cask | Set the field back to 0 and fit this tank below the separator | 0 |
| 7 | Towline | Fit the first-stage motor below Cask | 0 |

Leave the tanks full. Select **Fit**, then **Stages**. Event 0 ignites Towline. Event 1 releases the lower assembly and lights Kite. Check **Flight estimates** for a launch mass of 30,278 kg, 25,700 kg of propellant and an initial thrust-to-weight ratio near 1.54. If those values look wrong, check the selected attachment and the event for each engine. Close the estimate and choose **Save design**.

![The reference two-stage vehicle in the vertical bay](assets/sandbox_start.png)

To keep just the lower stage, select Cask. Use **Library → Assemblies** to [save and fit the tank and motor](28-assemblies.md) on another vehicle.

## Launch and fly to orbit

1. Choose **Roll out**. The rocket is on the launch deck with time paused. Keep the 150 km target and choose **Guide to orbit**. The computer uses the same engines and stage events that manual control uses.
2. Watch liftoff at **1×**. Switch to **5×** or **25×** to accelerate. Return to **1×** before T+133 s to see the first stage separate. The smaller upper engine continues the climb before coasting to the top of the trajectory.
3. At about T+295 s the upper stage restarts. Look for **Orbit established** around T+360 s. Pause and check the two apsides. With the full tanks above, both should read close to 150 km at about 3,703 m/s. Getting above the atmosphere alone does not ensure the vehicle will stay there.
4. Choose **Map** or press **M**. Click a point on the prediction. Cycle **Inertial** to see the rotating ground track. The prediction assumes a coast under gravity. Throttle, drag and contact can change the result.
5. Open **Flights**, follow the separated stage and choose **Primary** to return. Use **Save** and **Restore** to try restarting in flight. You can also pause and **Advance** a number of seconds in one step.

![Aster in orbit with the predicted track, high point and low point](assets/sandbox_orbit.png)

## Try a different design

Try **Library → Dart** for a smaller vehicle. Select the tank and search for `sprit`. Choose **Side → Mirror**. The preview shows what will move. Choose **Attach** to install the pair. **Adjust** changes all linked parts until **Unlink** is selected. Try a partial fill on one side and compare the centre of mass and thrust moment. Use **Undo** to recover the previous layout.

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

Choose **Assembly → Aircraft bay**. Choose **Library → Swift** if the bay already contains a different design. Roll out, enable **Damp**, select **Full** and activate **Stage 0**. Advance by eight seconds. With the default research jet the airspeed should exceed 40 m/s. Set the interval to two seconds, press Enter to leave the field, hold **W** while advancing, then release it. Check vertical speed, retract the landing gear with **G**, and trim the pitch. Use **C** to inspect the bank from outside or fly through the pilot sight.

![Swift selected in the horizontal aircraft bay](assets/sandbox_aircraft.png)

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

**Save design** files a blueprint in the current session. **Save** from either bay or the flight range writes the workbench, library, pinned parts, flights, detached bodies and guidance to disk. After restarting, choose **Restore**. To recover the previous valid range checkpoint, choose **Load backup**.

Changing bays files the active design and resumes the most recent design in the other bay. **Rotate copy** makes an independent version of the active design in the other orientation. Use Ctrl or Command with S to save, O to restore and Shift+O to load the previous checkpoint. The sandbox leaves earlier program and training saves untouched.

## What the simulation covers

The solver integrates translation, attitude, angular rates and actual propellant draw. Changing the hardware changes mass distribution, moment arms, propulsion, drag, lift, contact forces and available control authority. A separated stage becomes its own physical body. The camera, predicted orbit and structural overlays read these measurements. Catalog ratings can also describe hardware for systems still under development. The example flight does not pay credits, consume a warehouse item or earn research.

The engineering range currently uses a smooth spherical contact surface. Visible hills, the pier and the launch tower do not collide with vehicles. Bodies are integrated independently. Heating and loading are measurements, and no stress threshold automatically destroys a design. The guidance computer follows the [launch bearing](26-geographic-launches.md) at the pad. Press **H** to select a different flight plane. Aircraft and unusual assemblies may require manual control. See the [open review record](constraint-review.md) for the corresponding model choices.

## Reproduce the journey

```sh
python3 tools/check.py --suite mount_input
python3 tools/check.py --suite guided_flight
python3 tools/check.py --suite sandbox_day
python3 tools/check.py --suite sandbox_day --rendered
godot --headless -- --self-test
```

The sandbox journey opens the shipping game in four processes that share a temporary profile. It builds this design under the name Aster, follows the released stage, checks the achieved orbit, launches Swift and opens both flights again. It finishes by recovering the previous checkpoint. The packaged self-test uses its own temporary file.

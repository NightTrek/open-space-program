# Close approach in the engineering sandbox

**Pending human review.** These camera, input and instrument choices describe the docking display. They add no mass, fuel, clearance, speed, progress, payment or unlock rules. The two vehicles, working collars, contact and actuator authority all come from the berthing operation. The display has no campaign dependency.

## Fly a pass

Choose **Ports** to inspect the installed collars. The preview uses the actual exposed faces, including those installed on the tail. Compare their diameter, bearing, axial rating and engineered capture radius. The arrow buttons cycle each side independently. **Use these collars** requests the new pair and returns control to the pilot. The host can instead provide a receiver flying on a prescribed orbit. The collar selector identifies that case.

1. Select **Guide in** and then **Play**, or enter seconds and **Advance**. Choosing a controller leaves the simulation clock with the host. A step is a duration in seconds.
2. Watch closure and axial gap independently. Positive gap means the chaser is in front of the receiving face. Positive closure means the gap is decreasing. The three-dimensional distance between faces also includes the lateral offset. The tilt value compares the two opposed axes.
3. **Brake** tries to match velocity. **Hold** requests a standoff. **Retreat** asks the controller to move clear. The optional gap field uses metres for both standoff commands. Its empty value asks the solver for its default. On passing behind an unlatched port, retreat to a positive gap or request another guided approach.
4. At lock, the display reports the measured impulse, dissipated energy and face compression. **Release** uses the actual separation mechanism. A rebound, a miss and a joined pair have distinct outcomes. Closing the page pauses the host and releases any momentary commands. It does not erase the operation.

## Steering

| Action | Key or control |
| --- | --- |
| Translate left and right | A and D |
| Translate up and down | W and S |
| Approach and back away | R and F |
| Pitch and yaw | Up, down, left and right arrows |
| Roll | Q and E |
| Brake, hold or guide | B, H or G |
| Toggle normal speed | Space |
| Switch camera | C |
| Release a text field, close the selector or return | Escape |

During play, holding a direction key or button requests a momentary command. Opposing keys cancel each other. When paused, a pointer click sets an input for the next step. A second click clears it. **Clear commands** zeros the manual controls together. The percentage is a fraction of available controller authority, with 100% requesting full authority. Requests still use the real jets, propellant and wheels. Changing to manual input takes over from guidance.

To try a precise manual capture with the prepared test kit, begin aligned 14 cm apart and stationary. Set 50%, click **In**, then advance 0.25 s. Clear commands and advance another 2 s. The fitted Plover jets must spin up, consume propellant, spin down and drift to the actual latch. Different hardware can require a different impulse.

## What the camera shows

**Exterior** frames the two physical hulls. **Chase** places the camera over the pilot's shoulder. Drag to orbit, right-drag to pan and scroll to zoom. Double-click or select **Fit** to restore the initial composition. The camera fits the actual transformed part bounds. Recessed pressure doors, indexed markings and avionics access covers are decorative portions of their parent meshes. They contribute no separate forces or contact geometry.

**Port** sights directly along the chaser collar. Its virtual eye sits 2.15 collar radii behind the face and sees through the chaser. The lens adjusts with distance and angular offset to keep the target legible. Scrolling changes magnification. The amber mark is the chaser axis. The green outline projects the real receiving circumference, including its tilt. The top tick follows its dorsal axis. The bearing indicator points to an offscreen target. The rail readouts are independent of zoom. Capture margin accounts for misalignment and radius mismatch. The buffer readout uses the solver's instantaneous energy capacity.

**Instruments** uses the target-relative approach frame. Positive right and up locate the chaser on the indicated side of the target. An amber arrow projects one second of current lateral drift. It is a velocity aid and omits future acceleration. The scale expands to contain current and projected displacement. The nominal capture circle illustrates radial size. The port sight gives the reduced margin for the measured attitude. The attitude plot uses a separate scale and rotates the needle with roll error. The ideal stop estimate assumes immediate available reverse acceleration. Delay, rotation and propellant exhaustion can make the actual stop longer.

The renderer subtracts the double-precision inertial face positions before converting the resulting offsets to Godot vectors. It uses the same part models, moving atmosphere and star field as the engineering range. The Vela limb remains visible when the orbital solver omits surface collisions. The weather texture uses the range seed of 368. The angular limits in camera projection guard lens and pole singularities. They do not constrain flight.

## Host contract and tests

Mount `client/berthing/view.gd` beneath the program toolbar at (0, 76) with size 1280 × 724. Call `present(pair, running, issue)` after a command, clock update or restore. The host handles `command_requested(action, args)`, `play_requested(enabled)`, `advance(seconds)` and `back()`. A fresh pair resets local text fields and camera settings. Display updates do not advance either craft. The host owns the checkpoint and independent range time.

Run `python3 tools/check.py --suite berthing_ui` headlessly or add `--rendered` for screenshots. The separate phases cover actual keyboard and pointer events, real mesh placement, a prescribed station and alternate collar, manual capture, rebound, an offset miss followed by retreat and retry, guided approach, checkpoint reconstruction both before and after contact, and release. Nine captures check the viewport and control surfaces independently for visible contrast and detail.

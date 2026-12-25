# The Petrel flight deck

**Pending human review.** This is the interactive cockpit for the [carrier trial](aviation.md). The settings below are proposed controls and presentation conventions. No mission deadline, aircraft entitlement, pilot qualification, speed ceiling or financial consequence is implied.

## First flight

1. On the Cairn deck, choose **Guide** and **Play**. The guide releases the brakes, rotates on the runway and banks toward Shoal. Press **C** to move from the chase view to the pilot's seat, then to the external camera. Drag in the centre of the view to look around. The wheel changes zoom. Double-click to reset the current view.
2. Watch the heading and the aircraft marker. Heading is clockwise from the deck trial's positive X axis. On the local chart, X points right and Y points up. The amber arrow shows aircraft heading, the green strip marks the selected deck and the dashed line is the direct bearing. The pilot may fly a different path to line up with the runway.
3. Choose **Drills** and turn **Secure at stop** on if the guide should tie down or moor after landing. The separate **Secure** command requests immediate restraint at the current contact. Both use the physical support model. The action changes to **Release** after securing.
4. Choose **Advance time** to run the number of seconds in the adjacent box. The default 170 s is enough to complete this example flight in calm air from the starting deck. The landing time depends on the actual aircraft, wind and loading. **Deliver** asks the host program to transfer supplies. **Return** flies the lighter aircraft back to its home deck. Allow about 200 s for the calm-air example.
5. The left panel shows cargo, fuel and the lab module separately. **New flight** asks the host for another aircraft. The arrows beside the aircraft number select a previous or next flight. The host retains the existing craft.

The attitude instrument rotates opposite the bank angle. Raising the nose lowers the horizon under the fixed aircraft symbol. The reference marks are spaced by 5°. Airspeed, ground speed, estimated level-flight stall speed and vertical speed (V/S) are in m/s. Altitude is in metres above mean sea level. Angle of attack (AoA), pitch and bank are in degrees. The nominal stall-speed readout is advisory. Actual stalls depend on local airflow over the wings.

## Pilot controls

| Control | Effect |
| --- | --- |
| L, H, M | Guide to the destination, hold the present flight conditions, or take manual control |
| W / S | Lower or raise the nose while held |
| A / D | Bank left or right while held |
| Q / E | Yaw left or right while held |
| − / +, X, Z | Reduce or increase throttle, cut thrust, or request full throttle |
| [ / ] | Trim the nose down or up |
| B, F, G | Toggle brakes, flaps or landing gear |
| V | Fly to the alternate deck |
| C | Cycle the camera |
| Space | Play, pause or stop a time jump |

A direct actuator command takes over from the guide and releases any deck restraint. Drag a bar to hold a setting. A double-click or Home zeroes that bar. The arrow keys make fine changes with a bar focused. Keyboard deflections return to the prior setting on release. **Center** zeros pitch, roll and yaw. The example keyboard throw is 35% of actuator travel. Trim moves the actuator by 2.5% and the throttle keys move it by 5%. The bars cover full travel. These increments tune the input feel only.

**Targets** selects the receiving deck. Enter a desired altitude, track and airspeed and choose **Hold targets**. Wind X, Y and Z are editable in local m/s. Each set of three fields is validated together. Enter applies the focused group. Escape leaves a field without applying changes. A text field consumes its own keystrokes.

**Drills** includes a stall exercise, engine shutdown and restart, a power-off glide and a powered sea approach. For the diversion trial, select **Stall drill**, advance 40 s, then choose **Divert**. Inspect the stall count and the last event. For the water trial, choose **Guide** on a fresh aircraft, advance 45 s, then choose **Engine off**. Assisted flight selects a glide. A manual pilot can select **Glide**. **Drop lab** asks to discard the detachable module. At water contact choose **Rescue cargo** to recover the separate supplies. **Restart** and **Guide** allow the lighter craft to take off from the water.

## Host contract and time

The [cockpit](../../client/aviation/cockpit.gd) is a 1280 × 800 Control. The top 72 px belong to program navigation. Its [aircraft view](../../client/air_art/view.gd) depends on the shared flight geometry. The [instruments](../../client/aviation/instruments.gd) and [control bars](../../client/aviation/lever.gd) render measured state. No renderer moves the physical aircraft.

- Call `bind_aircraft(model)` with a configured or restored Aircraft. This pauses the page and clears its pending jump. Call `set_fleet(index, count)` with a zero-based index. Call `refresh()` after host-side edits and `set_notice(text)` for a host message.
- The model advances only while the page is visible. `advanced(seconds)` fires after each interval, including fractional ticks. The host advances the rest of the world by that exact duration and excludes the selected aircraft. `changed()` reports direct model commands.
- `request(action)` delegates `new`, `prev`, `next`, `desk`, `deliver`, `recover` and `jettison` to the host. The cockpit never posts money, duplicates a cargo transfer or replaces a fleet member itself.
- A paused command edits the model while keeping time still. Use the rate buttons or enter a custom positive playback factor and press Enter. The time controls offer one-second, ten-second and user-entered intervals. A jump leaves playback paused. `pending_seconds` is the unprocessed portion. Space, Stop, Cancel, `set_paused(true)`, loss of application focus or leaving the page clears it. Leaving the page also releases held keys.
- For responsiveness the page normally advances a jump in three-second batches per physics callback. More callbacks process the balance. This is a work scheduling choice, with no total duration limit. The optional zero-argument `can_skip` callable can certify that all other vehicles and world systems can accept a single interval. Only a secured aircraft and a positive host response enable that shortcut. Without the predicate, the page continues in batches.
- Saving mid-jump records the reached aircraft and world state. Restoring resumes paused at that instant. The UI never queues the remaining jump again. Camera, text drafts, held-key bindings, event label and playback controls are local presentation state. The physical actuator settings, guidance and restraint persist in the aircraft snapshot.

## Evidence and review

Run `godot --headless -s tests/aviation_ui.gd` with the aircraft visuals present. The [viewport suite](../../tests/aviation_ui.gd) accepts the following optional arguments.

| Phase | Journey |
| --- | --- |
| `-- air_ui_controls` | Input focus, trim, emergency commands, target validation, partial time, cancellation and hidden-page controls |
| `-- air_ui_pilot` | Manual takeoff and banking, an empty aircraft on a second home deck, save during a jump and a 500-day secured advance |
| `-- air_ui_delivery` | Fly to Shoal, inspect the approach from the pilot seat, secure, hand over the consignment, fly home and secure again |
| `-- air_ui_drills` | Stall, recover, divert, then fly an engine-out mission, jettison a module, rescue supplies, moor and restart |

Running the suite on a graphics display adds six frame captures and checks visible instrument and environment pixels. These tests use Godot viewport mouse and keyboard events. They do not certify hardware drivers, controller feel, monitor latency, real-time graphics performance or the host's external economic posting. The host integration suite owns that last check.

The chart is a local overview. Long translated names and tightly grouped custom decks can overlap. A human pass should review button reach, contrast in bright cloud, trim sensitivity, camera comfort and the proposed batching interval. Adjust those conventions in the cockpit without changing the saved physics or custody records. Review of the ideal mooring impulse is recorded separately in the [carrier proposal](aviation.md).

**Human reviewer and decision remain pending.**

# Vela assembly hall

**Pending human review.** This is a presentation proposal for YARD-02 and YARD-03. It introduces no limits on part combinations, draft size, flight, mass or loading. All controls send the existing editor's commands. The catalogue, fit rules and undo history belong to the yard.

## Walk around the vehicle

Select an engine, tank or payload in the view. The arrows below the vehicle cycle that component. Selecting a stage in the firing order also chooses the corresponding assembly. **Separate** exposes each interface. **+ Stage** inserts above the selected mount, including beneath an otherwise bare pod. The original stage cards and inspection controls stay available in the compact editor.

- **Full bay** expands the work area below the main navigation. **Editor** returns to the compact view.
- Drag to orbit. Middle-drag or right-drag to pan. The wheel changes the camera distance. **Focus** moves close to the selected part. **Fit** or a double-click restores the whole stack.
- **Mass** marks the wet and dry centres along the assembled axis, measured from the base. Markers are separated horizontally for legibility. **Loads** shows the estimated axial force and mean pressure at the selected upper mount on ignition. Press an active overlay button to turn it off.

The shared view receives `present(draft, selected_index, separated)`. It emits `stage_selected(index)` and `edit_requested(action)` for the host to apply. `expanded_changed(on)` lets the host manage the visibility and keyboard focus of its other controls. Camera settings are local and do not enter a design or flight record. The room and materials are built on demand. A triangle mesh derived from each visible part handles selection. The hall cuts away around the eye, including an inspection view beneath the turntable. The subviewport redraws when the view changes.

## Estimates and assumptions

The catalogue supplies masses, tank areas, propellant and thrust. A circular tank has radius equal to the square root of its area divided by π. The display estimates tank height from capacity at 1,000 kg/m³, the tank radius and allowance for supports and end caps. Nozzle lengths, interstage clearances, the capsule rack and the size of the hall are visual choices. All hardware and industrial fittings are original procedural geometry, including the shared flight capsule. There is no random seed.

The view locates each component's mass at its axial midpoint. The wet centre is the sum of each midpoint times its mass divided by total wet mass. The dry calculation retains all attached structure, the pod and cargo while emptying every tank. Showing the components apart changes only their display positions. A centre marker follows the part containing that height, and its reported coordinate always uses the joined stack.

For stage i, take its ideal axial acceleration under thrust as Fᵢ / Mᵢ, using the ignition mass from `Yard.stats`. The top interface carries the remaining upper mass Uᵢ, including the pod. Under uniform gravity in free flight and neglecting drag, its transmitted axial load is Uᵢ Fᵢ / Mᵢ. Dividing by the projected tank area gives a mean pressure for comparison. For Kestrel the first mount carries 7,400 kg at 480,000 N thrust and 30,400 kg ignition mass, about 116.84 kN or 14.61 kPa over 8 m². This display does not model local material stress, wall thickness, buckling, torque, transient forces, thrust misalignment or a failure envelope. It cannot certify a structure or block launch.

## Verification

Run `godot --headless -s tests/bay.gd` for catalogue coverage, mass and load examples, camera input, rotated mesh selection, part changes, undo, mount insertion, payload selection, selection by serial after a move and launch snapshot isolation. Run `godot --audio-driver Dummy -s tests/bay.gd` with a display to also capture eight views in `reports/bay-*.png`. Inspect the saved frames for framing, readability, distinct hardware and illumination. The image checks look for light, shade and colour variation in the vehicle region.

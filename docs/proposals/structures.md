# Outboard construction and stage loads

**Pending human review.** This is an implementation proposal for the structural parts of YARD-01 through YARD-04. The sample geometry, sockets, fuel manifold, performance, masses and diagnostic displays are editable design choices. No limits on kit counts, mounting clearances, torque, loads, permissible configurations or launch readiness are proposed as gameplay rules. Overlap and off-axis thrust are advisory. Review the schema and catalogue before publishing compatible content packs or changing their values.

## Build and inspect

1. Open **Shipyard** and choose a firing stage, then **Mounts**. Left and right arrows on the left panel select adjacent stages or installed kits. Choosing a fitted part in the compact yard opens it directly. The tank's lower, middle and upper socket buttons have corresponding pick points in the 3D view.
2. Select a kit. **Single** places one, **Mirror** reflects across the YZ plane and **Radial** spaces a ring at equal azimuths. Set the radial count to a positive whole number. A mirrored pair at 90° gives opposite X locations. A pair at 0° coincides and displays a clearance warning.
3. Enter azimuth in degrees, stand-off in metres and axial shift in metres. Drag a ghost by its ring to turn or slide it. The translucent preview has its own mass and load report. **Attach** or **Apply** commits the transaction. **Reset** reverts the controls. A draft can be saved while previewing and only its committed edits are written.
4. An edit or removal acts on the whole link. **Unlink** makes the selected fitting independent at its present position. A final unpaired member becomes independent too. **Copy as new** starts a single preview 45° farther around the same tank. Undo and redo include selection, links, fitted parts, stage order and catalogue changes.
5. Compare **Ignition** and **Cut-off**. The first assumes a full stage. The second takes the instant just before thrust ends, with the selected stage empty and all later stages still full. Both omit earlier dropped stages. **Stage dry** and **Retained** show the two masses at a subsequent whole-stage release.
6. Use **Focus**, **Fit**, orbit, pan, wheel zoom and **Separate** as in the [assembly hall](bay.md). **Done** returns to the full bay. **Editor** returns to the compact yard, where stage totals include every installed fitting.

## Blueprint contract

The first committed fitting upgrades this draft from `yard/1` to `yard/2`. New stock presets keep the old schema. Undoing the upgrade restores the original record. A stage is the parent of a flat array of children. Its serial survives reordering. Child IDs are positive integers unique in a design, independent of array position. Graph edges always run from the stage to a child, so there is no recursive reference. A child contains exactly these eight fields.

| Field | Meaning |
| --- | --- |
| `id` | Identity of the installed kit |
| `part_id` | Catalogue key in `Assembly.PARTS` |
| `link` | Zero for independent, otherwise a group ID scoped to one stage |
| `mirror` | Reflected handedness of the hardware, retained when unlinked |
| `socket` | `lower`, `middle` or `upper` on the tank |
| `angle_rad` | Rotation about +Y from +Z towards +X |
| `stand_off_m` | Radial spacing between nominal surfaces |
| `axial_offset_m` | Displacement towards the nose from the socket |

The default socket heights are 19%, 50% and 81% of tank length from its lower end. A child's centre is at radius `core_radius + kit_radius + stand_off`. All parts face +Y. Assemblies use a stage origin at the base of its engine. The review uses assembled positions from the vehicle base and the selected stage's `base_m` for local readings. Pulling assemblies apart in the view leaves all mass properties unchanged.

`Assembly.parts(stage)` resolves the saved children into individual SI dictionaries for analysis and rendering. `Hardware.make(part, material)` creates an original procedural mesh at the resolved coordinates. Mesh picking shares the rendered triangles. During a drag, unchanged shapes retain their meshes. Numerical fields preserve full precision when another field changes.

| Kit | Dry kg | Fuel kg | Thrust kN | Exhaust m/s | Reference area m² |
| --- | ---: | ---: | ---: | ---: | ---: |
| Sprit booster | 240 | 1,500 | 46 | 3,100 | 0.9 |
| Manta booster | 520 | 3,800 | 119 | 3,250 | 1.7 |
| Pearl tank | 130 | 1,050 | 0 | — | 0.77 |
| Tide battery | 90 | 0 | 0 | — | 0.33 |
| Reach relay | 115 | 0 | 0 | — | 0.52 |
| Shelf sounder | 155 | 0 | 0 | — | 0.43 |
| Trim mass | 100 | 0 | 0 | — | 0.196 |

All engines on one stage share a common propellant manifold and throttle. Total mass flow at full throttle is the sum of each engine's thrust divided by its own exhaust velocity. Effective exhaust velocity is total thrust divided by total mass flow. The stage record stores the resolved `dry_kg`, `fuel_kg`, `wet_kg`, `thrust_n`, `exhaust_mps` and `area_m2`. Reference areas add without shielding. This supports the original planar flight solver's scalar inputs. Guidance, fuel use, staging, ideal Δv and burn time use those aggregate values. Flight gets a detached snapshot.

A save must match the resolved catalogue fields and preserve valid identities, shapes, scalar types, link membership and mirror direction. The two derived nonintegral values may equal their exact full-precision Godot JSON round trip, which can differ from the computed binary64 value by a rounding bit. Failed proposals leave the draft and history intact.

## Engineering estimates

For each mass `m`, height `h` and radius `r`, approximate a uniform solid cylinder with principal moments `Ixx = Izz = m(3r²+h²)/12` and `Iyy = mr²/2`. All cylinders are parallel so rotating around their symmetry axis preserves these moments. Combine two components of masses `a` and `b` using the mass-weighted centre and the parallel-axis increment `ab/(a+b) × (|d|² I − d dᵀ)`, where `d` is the vector between centres. The tensor includes all three off-diagonal entries. The dry review removes propellant from every stage. A mass marker follows the selected configuration.

Parallel +Y thrust gives `τx = zCM ΣF − Σ(zF)` and `τz = Σ(xF) − xCM ΣF`. Roll torque vanishes. The signed kit reaction is `mkit ΣF / M − Fkit`. A negative value means the kit pushes the stage. The top connection transfers `Mupper ΣF / M`. These rigid-body estimates neglect transients, flexible mounts, gimbal response, propellant slosh and aerodynamic moments. The bay computes and displays the torque without introducing an attitude integrator or imposing structural failure. Kit envelopes use cylindrical clearance, excluding brackets and small details. The electrical and instrument fittings currently affect mass, inertia, area and placement. Electric and data networks remain future work.

## Evidence

- `godot --headless -s tests/structures.gd` checks links, edits, invalid records, tank changes, round trips, flow, mixed stages, dry and wet tensors, reaction forces and a real ascent. The YARD-03 reference reproduces the 2/11 m shift and 4,000 N m torque of the unbalanced rack.
- `godot --headless -s tests/structure_ui.gd` drives the running game with mouse and keyboard events from placement through save, restore, launch and orbital insertion. With a display, run `godot --audio-driver Dummy -s tests/structure_ui.gd` to compare fitted and translucent pixels at both predicted locations and inspect `reports/structure_*.png`.
- Stock editor and mission regression coverage lives in `tests/yard.gd`, `tests/bay.gd`, `tests/bay_flight.gd` and `python3 tools/verify.py`. No randomness is used.

The acceptance work for moving control surfaces, independently valved feeds, custom subtree libraries, material failure and free-flight attitude response remains separate. These checks cover the present stage-and-kit graph and its numerical and visual integration.

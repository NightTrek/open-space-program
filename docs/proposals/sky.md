# Viewing six-axis flights

Pending human review. These are rendering defaults. The visual observer has no physical authority.

## Try it

Launch a vertical design or take a horizontal design to the runway. Drag the middle of the scene to look around. The wheel moves the exterior camera or changes lens angle in Pilot. Double-click to recentre. The left, right, top and lower controls remain available while the camera is active.

* **Chase** follows the current assembly in a frame with local gravity down. It turns with aircraft heading. Nearby stages remain in frame just after release, and the camera returns to the selected assembly as they recede.
* **Broadside** turns toward the flank to inspect a bank, control deflection or separation.
* **Pilot** rides just in front of the assembly’s forward tip. The amber caret indicates the longitudinal axis. The cyan circle with wings indicates velocity relative to rotating ground. A crosswind or sideslip may separate these cues. At rest there is no velocity direction. A direction outside the glass has no marker.

## Coordinate and observation contract

`client/sky/view.gd` is a Control over a 1280 × 720 area under the navigation bar. Call `present(craft, others)` with active and separated `core/rigid/craft.gd` objects. `others` defaults to an empty array. All bodies should share an epoch and a planet. Use `cycle_camera()`, `camera_name()` and `frame_all()` for the host’s controls. The camera accepts input only within local x 260–1020 and y 40–575. These margins match the flight instruments. A hidden panel ignores pointer input. Repeated presentation of the same paused pose and commands leaves the offscreen target unchanged.

The scene subtracts inertial centres of mass in double precision before placing models in a tangent frame. The solver uses +Y for the nose and +Z for the dorsal side. A horizontal vehicle initially faces −Z in the world. The root of each visible assembly is offset by its current centre of mass. For a fractional tick the observer predicts only the sub-tick displacement and rotation using the last published velocity and body rate. It does not advance the solver. This approximation can differ slightly from the next completed step during fast burns or contact.

Assembly studio meshes are reused, including braces from displaced wheels to their parent shell. Enabled control surfaces use the solver’s deflection convention. Retraction follows the solver’s gear visibility rule. Nozzle direction follows gimbal demand. Visible exhaust depends on ignition, the local propellant pool, actual spool and current atmospheric performance. A canopy follows the part’s local relative flow and area times its inflation fraction squared. The glow around fast atmospheric entry illustrates flow and density. Use the thermal instruments for measured temperatures.

## Proposed visual assumptions

Vela’s ocean and 4.6 km cloud shell use ray intersections with concentric spheres. The scene uses the supplied radius and rotation. Weather, sky colour, night lights, the fixed inertial sun direction, coastal relief and star distribution are illustrative. The pier lowers the apparent waterline locally. The 2.1 km × 68 m runway follows the curvature at the launch meridian. The near archipelago fades into the horizon. Buildings, hills, the waterline adjustment and runway dimensions have no collision or navigation rules. Contact still follows the solver’s surface. The launch tower scales to the first assembly presented. Opening a restored flight after undocking can therefore show a differently sized service tower. Proposed camera pitch and optical stops prevent an inverted exterior view or degenerate projection. They do not restrict vehicle rotation, thrust, range or assembly size.

All geometry and shaders are original project artwork. Weather noise uses seed 368, island relief uses 73433 and the launch vapour uses 42097. The visor is an inspection instrument shared by all designs.

## Reproduction

Run `godot --headless -s tests/sky.gd` with the catalogue, studios and rigid-body branches integrated. Run `godot --audio-driver Dummy -s tests/sky.gd` on an isolated display for rendered checks. The `SKY.` cases include pointer input, physical takeoff, independent released branches, a saved orbit, a thermal pass, a deployed canopy, moving surfaces and a stationary aircraft on a rotating world. The rendered path writes `reports/sky_*.png` for deck, detail, ignition, climb, split, orbit, dusk, return, canopy, runway, bank, broadside and pilot.

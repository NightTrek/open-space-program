# Atlas clocks and map frames

**Pending human review.** This proposed display correction leaves the flight, schedule, world catalogue and saves untouched. The dates and zoom levels below are test observations. They impose no restrictions on a player.

## Keeping the trail attached

A history point stores the ship's solved position in metres and the same absolute epoch as the first point of the unpowered forecast. Time waiting for the next physical tick belongs to the range clock. Including that pending fraction in the timestamp of an already solved position makes a moving origin translate the history too far. Atlas now records the point after building the unpowered forecast and uses its `world_s`. Neither the camera nor the history performs a second clock adjustment.

The [reference check](../../tests/astrodynamics/atlas_reference.gd) starts a Dart at world time 10,782,000 s and advances one second plus seven eighths of a tick at 120 Hz. Before the change the newest history point missed the ship's marker by 13.699 m in Skein's frame and 65.219 m in the stellar frame. The latter was a visible 65.219 pixels with the marker onscreen at one metre per pixel. The corrected points coincide in both frames.

## Fitting a transfer

**F** and **Fit** reapply the transfer's original frame. A planet and its moon use the planet as their common origin. A transfer between siblings uses their parent. After dismissing the proposal, fitting returns to the ship's local orbit.

A Vela to Orra transfer from the same delayed flight originally changed from Star to Vela on refit. This moved the plotted origin by 20,000,000 km. The test compares the arrival body, pin, marker positions, light rays, screen position and scale before and after a pan and refit. It also checks that the real ship and burn queue remain unchanged.

Run `python3 tools/check.py --suite atlas_reference --phase-timeout 0` and repeat with `--rendered` to capture the resulting transfer map.

## Landmarks at a shared instant

Atlas reads each globe's angular velocity in radians per second from the same edition-bound environment used for its atmospheric outline. The current ship's environment remains authoritative for its primary. Changing camera origin translates positions and leaves inertial axes parallel. To recover a body-fixed landmark, rotate its inertial direction through the negative of that body's angle at the inspected world time. Use the same transform for the direction toward the star when comparing the globe with a ground chart.

The existing edition supplies zero angular velocity for every standard body. The [orientation check](../../tests/astrodynamics/atlas_orientation.gd) substitutes distinct angular velocities in a detached test view, including a tilted axis and a separate active-flight override. It independently rotates the vector (−2, 3, 1) normalized to the unit sphere, then checks the inverse on each globe. Camera changes include local orbit, the stellar view and both target frames. Two additional test craft start above the same body-fixed landmark at the selected future epoch. The local ground chart obtains its own coordinates and light from each of those flights.

At 10,782,723.25 s the earlier inactive-body transform displaced this landmark by 84.18° on the synthetic Skein case and 3.44° on the synthetic Orra case. The checks compare the corrected direction, longitude, latitude, light and the material's actual transform. The synthetic values are test inputs only. They leave the edition, spacecraft and other Atlas instances untouched.

Run `python3 tools/check.py --suite atlas_orientation --phase-timeout 0` and repeat with `--rendered` for the two globe images.

## Questions for Worlds integration

- The local chart still infers a body from mass parameter and radius. Future editions with identical parameters need an explicit key per piece for naming, grouping and surface selection. The atlas already receives edition keys from the range.
- Atlas uses the system root as its luminous source. Other light readers currently refer to the ID `star`. The starter deck and local chart keep a fixed inspection light at Vela. Decide which displays should show astronomical daylight before interpreting their colour differences as time errors.
- The globe mesh table, colour map and shader indices rely on the same four entries in `Surfaces.ORDER`. Unknown terrain currently falls back to Vela. The depth layout places each globe at its sorted index within a fixed camera range. A wider catalogue needs an explicit surface and depth mapping.
- The current ephemeris and rotation convention assume a single inertial axis set, a common zero-angle epoch and a constant spin vector per body. A future prime meridian offset or time-varying rotation needs one body-fixed transform shared by the flight camera, ground chart and Atlas.

## Isolated origins

A flight may lack a catalogue key or carry an incompatible edition. Its local trajectory remains useful, but the word “Local” cannot identify a common origin. The [isolation check](../../tests/astrodynamics/atlas_isolation.gd) presents a rejected edition and an explicitly isolated flight with identical gravitational parameters. Previously the map superimposed their paths, asserted a 13° mutual inclination and offered two crossings. **All worlds** then tried to draw these crossings without positions or times. Retiring the selected flight could leave a display label in the body picker where a real key was expected.

**Local orbit** now shows the active flight's own curve, marks, history and proposed burns in its isolated origin. **Focus** can inspect the selected isolated flight on its own. Neither view combines unrelated paths, labels, click targets or plane markers. A catalogue overview still shows bodies and flights with verified frames. A known flight number identifies each isolated view even when both ships have the same name. Reordering the flight list keeps the focused object. Retiring it or reintroducing a valid identity for it returns the camera to the active flight. Restoring a shared edition restores relative measurements without moving, scheduling or switching either craft.

Run `python3 tools/check.py --suite atlas_isolation --phase-timeout 0` and repeat with `--rendered` for both isolated views.

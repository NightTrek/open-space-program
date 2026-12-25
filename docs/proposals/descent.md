# Surface guidance and airless landings

**Human review pending.** These instruments and optional planning methods
leave the flight model, stage authority, vehicle limits, save format,
available controls and outcomes unchanged. No new landing success rule,
speed limit, parts requirement or time limit is proposed. Numerical choices
below describe an estimate, the interface or a test. They have no effect
on whether the player may fly or where a vehicle can make contact.

## Fly it

1. Open surface guidance with **L** in flight. Opening pauses the range.
   **Space** runs at 1×. Enter a duration and use **Advance s** to step.
   **L** or **Esc** returns to the previous flight camera. **N** opens the
   existing maneuver editor.
2. Click the surface to mark a site, or enter latitude and longitude in
   degrees, positive north and east. Zoom with the wheel. **Fit** restores
   automatic scaling. Select **North up** to switch to track up. Right-click
   clears the mark. Forward and right are relative to the ground course,
   falling back to north and east when stationary.
3. For manual approaches, follow the signed vertical rate, horizontal
   speed, course and local steering corrections. **W/S** pitch, **A/D**
   roll, **Q/E** yaw, **Z** full throttle, **X** cut and **G** gear match
   the flight deck. A manual command interrupts active guidance. The
   percentage field also accepts fractional demand. Focused text fields
   keep typing separate from the flight controls.
4. For a repeatable airless trial, launch the stock Spire to a 150 km
   Vela orbit and fly the finite two-burn transfer to 120 km above Skein.
   While coasting there, choose **Free site** for an untargeted descent
   or mark coordinates and choose **Aim at site** for a targeted attempt.
   **Rehearse** runs the selected mode from the indicated release delay.
   Free site uses the mark only to measure miss. The default 30 s is editable.
   On an existing impact trajectory the planner works from that approach
   directly and the orbital release field has no role.
5. Check the estimated first-contact speeds, location and fuel. **Use
   burns** or **Replace burns** places a reversible unarmed draft.
   Inspect it with **Burns** or explicitly **Arm** to fly. **To next burn**
   advances to a trigger. **To contact** advances to the predicted contact
   when a matching accepted rehearsal is still available.
6. If desired, choose **Secure on contact** before rehearsal and arming.
   The existing restraint records impulses after the engine is off and the
   contact solver has registered a real impact. The trial does not turn it
   on. Without restraint a landing can roll or tip. A peak impact reading
   is the largest normal contact speed recorded on the vehicle to date.

## Frames and accuracy

`core/descent/monitor.gd` reads the current craft without advancing it.
An inertial state relative to the current gravity centre is transformed
using the same local age and rotation as flight. The surface velocity is
`v - omega × r`, expressed in rotating axes. North is −X, zero longitude
is +Y and east there is −Z. At the pole the zero meridian defines the
display tangent. At an antipode there is a distance but no unique course.

The azimuthal equidistant chart preserves arc length from the subpoint.
Its inverse determines clicked coordinates in double precision. Only
the final screen positions and world shading use graphics floats. Fit
starts with the larger of 50 m, altitude and the distances to known
marks. Manual scaling spans distinct representable directions up to the
shortest-arc disc. A white chevron shows ground course, a diamond marks
the site, an amber cross shows coast contact, and a violet square shows
the rehearsed landing. Labels move apart when points share a pixel.

Hull clearance adds the signed lowest deployed hardware offset to
centre altitude, using the contact solver's local tangent plane. The
ballistic forecast searches the first possible support crossing using
the current gear, angular sweep, radial acceleration bounds and physical
tick resolution. The inward acceleration bound subtracts the smallest
centrifugal term in the envelope from the largest gravitational term.
This keeps a low circular pass inexpensive even when the bounding box
intersects the ground for an entire orbit. The search refines a bracket
with weighted false position and falls back to bisection when the
secant estimate rounds to an endpoint. During an analytic free turn
it rotates the vehicle. For an unsupported free turn the forecast holds
the current pose and flags that assumption. The forecast stops at a
gravity transition. No crossing during the current pass does not imply
a permanently safe orbit.

The survey uses the shared world shading. Terrain relief is visual.
The actual contact surface is spherical. Drag, lift, future control
inputs and future burns are absent from the coast line. The display
calls out atmospheric bodies, active power and guidance. The coast
estimate is for orientation on atmospheric entries. Only the airless
model has a finite-burn descent solver in this proposal.

## Braking and physical rehearsal

The ideal instrument holds gravity and thrust acceleration fixed and
assumes a level tangent plane, instant alignment and immediate thrust.
For downward speed D, horizontal speed H and full acceleration A, arrest
time t is the positive root of
`(A² - g²)t² - 2gDt - D² - H² = 0`. Arrest height is `D t / 2`.
A positive coast margin indicates a possible wait under those local
assumptions. It does not account for turning time, spool, orbital
curvature, aerodynamic forces, mass change or pilot delay.

`core/descent/landing.gd` proposes ordinary maneuver nodes by firing the
real controller on copies. The initial orbital node removes velocity
relative to the surface. The main burn aims initially for 50 m and a
4 m/s sink, allowing for the distance covered per ignition tick and
lateral impulse from a tilted final burn. The last pulse is refined in
integer control ticks. These are starting aims for numerical shooting.
The calculation stops on a non-improving residual or when it resolves
the time bracket to the physical ignition tick. A one-second batching
interval makes active trials cancellable without changing a physics step.
The controller search uses the remaining full-flow burn duration and
slew lead as a convergence estimate. A failure to find a proposal
does not establish that the real vehicle cannot land.

The final schedule is replayed continuously from the selected flight.
The first actual solver contact supplies the reported arrival time and
coordinates. Vertical and horizontal rates are the ballistic estimates
immediately before that contact following the measured final cutoff.
The reserve and use are measured from the real consumed propellant.
No body coordinates, attitude or velocities are installed in the player
flight. The draft and live controller persist using their normal records.
Survey marks and detached trial results are local to the instrument.
Changing hardware, controls, time or the active craft invalidates an
unaccepted rehearsal.

## Targeting a marked site

**Aim at site** keeps the chosen release delay fixed. The seed solves
for the tangential velocity at the apocentre of an ellipse whose first
inbound surface crossing meets the mark. For release radius r, impact
radius R, surface angle θ, k = 1 − cos θ and h = (r − R) / R, the
squared speed is `(mu/r) k/(h+k)`. Half the squared chord retains accuracy
for small θ. Kepler's equation gives flight time. The solver brackets
arrival between the release epoch and the half-ellipse limit, rotating
the target into the inertial frame at each trial arrival. The launch
epoch is retained by the shared moving gravity reference.

Each numerical correction uses two inverse arcs, one to the requested
site and one to the recorded first touch, at a common arrival epoch.
Their velocity difference adjusts the next proposed release. Rehearsals
continue while the measured miss decreases and the correction exceeds
the existing maneuver controller's residual precision. The best
candidate is replayed continuously from orbit before display. The player
may cancel without changing the course, controls or maneuver history.
Changing a mark cancels a stale targeted calculation. A draft already
installed still contains the commands the player accepted.

Miss is great-circle distance from physical first touch to the mark.
Forward and cross-range describe the same error in the tangent frame
of the original release plane, transported into body axes at contact.
Positive cross-range points right. The display falls back to local
north if the course at that point is ambiguous. Pre-contact drift and
normal impact speed are independent of this positional error.

This solver needs a surface-clear airless orbit and enough active-stage
authority to fly the three arcs. It does not search alternate departure
times, later revolutions or staging sequences. A measured approach may
still miss a mark. A failed trial is not a general reachability verdict.
The selected mode never changes a live state or an installed draft on
its own.

## Verification

Run the following focused suites using stock Godot 4.7.2.

```sh
python3 tools/check.py --suite surface_math --phase-timeout 0
python3 tools/check.py --suite descent --phase-timeout 0
python3 tools/check.py --suite descent_root --phase-timeout 0
python3 tools/check.py --suite descent_alignment --phase-timeout 0
python3 tools/check.py --suite descent_survey --phase-timeout 0
python3 tools/check.py --suite descent_firing --phase-timeout 0
python3 tools/check.py --suite descent_arcs --phase-timeout 0
python3 tools/check.py --suite descent_target --phase-timeout 0
python3 tools/check.py --suite descent_controls --rendered --phase-timeout 0
python3 tools/check.py --suite descent_day --rendered --phase-timeout 0
```

The radial analytic case and moving hull cases compare forecast and
first physical contact at 30, 120 and 144 Hz. The survey exercises polar
and antimeridian picks. The unrestrained orbit test checks physical
contact without a ground restraint. The sandbox journey uses ordinary
navigation and maneuver controls, fresh processes during powered
flight, a chosen restraint and a restored landing. Its sub-1 m/s impact
assertion is a regression target for that one setup only.


The targeting tests propagate independent conics, then re-fly proposed
finite commands across rotated and inclined frames, a polar pass and
the ±180° seam. Separate cases cover a spent budget and invalid marks.
The first landing branch opens the same transfer checkpoint in a fresh
process and flies to an off-track mark without enabling restraint or
writing a save. The free-site branch then starts independently from
the parked checkpoint. The 10 m target tolerance in these tests measures
the examples only and does not limit player commands.

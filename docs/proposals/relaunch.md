# Airless launch and return

**Human review pending.** These guidance choices, displays, numerical
methods and tests describe a sandbox flight. They do not impose new
world, distance, fuel, stage, clock, success or vehicle limits. A pilot
may take the controls at any time.

## Heading and flight frame

A compass bearing is measured clockwise from local north. East is 90°,
south 180° and west 270°. The command wraps whole turns. Ground axes use
the same body rotation, local age and pole convention as surface guidance.
At an exact pole the display uses the tangent at the zero meridian.
Near a pole it retains the measured longitude. There is no unique
eastward direction at a pole.

The selected tangent and the radial direction define an inertial plane
at engagement. For an untilted rotation axis the ideal inclination obeys
cos i = cos latitude × sin bearing. Thus east is prograde, west is
retrograde and north or south makes a polar orbit. The actual solver
rotates the local vectors into the flight frame and derives the plane
normal by a cross product. Inclination is measured from the simulator's
reference equator whose north is −X. A tilted body can differ from the
simple latitude formula.

Heading means the intended orbital tangent at departure. The vehicle
inherits surface velocity. Rotation can help, oppose or cross the
intended track. The airless pilot steers against measured cross-plane
velocity. It does not erase the distance covered while turning. A
finite-duration launch can finish in a slightly different plane.

The default Vela launch retains the previous steering reference. An
explicit bearing chooses a local plane. A newly requested airless launch
defaults to local east. Existing saved launch programs resume with their
original phases and stored plane. The guidance envelope and nine program
fields remain compatible. The optional argument to `guide` is a compass
bearing in degrees. The target altitude remains metres above the sphere.

## Airless departure

A new guidance request checks the selected stage before releasing any
restraint. It needs an active, fed, restartable engine for the planned
cutoff and insertion. The player chooses any staging actions for this
airless departure. The controller does not stage, supply propellant,
move the vehicle or change the gravity model. A rejected request leaves
the current flight alone. Arming while paused preserves the anchor until
the flight actually advances.

The first control interval commands release, clears the automatic
restraint and requests full power. After departure the controller damps
vertical speed and steers toward the transfer velocity. For radius r and
target radius R it evaluates v² = (2 μ / r) R / (r + R). The radius and
the horizontal velocity deficit are recomputed while the mass changes.
A 2.5 s vertical damping time is a steering parameter. Launch sequencing
uses the previous launch pilot's 10 Hz cadence, then the maneuver pilot's
20 Hz cadence and finally individual solver ticks to meter a pulse.

After cutoff the coast advances to the predicted apex minus half the
estimated burn duration and spool delay. The exact ignition tick uses
the existing `next_tick` field. Unlike an ordinary one-second control
update, this coasting state can span the physical time to the next
apoapsis. Restoring it checks that the delay fits the bound orbit.

Insertion continually compares the measured velocity with the local
circular tangent. The same maneuver pilot buys pointing corrections
through gimbal impulse if hardware has no reaction wheels. The reference
rotates during alignment. The tracking transition includes one second
of natural orbital rotation in its settling estimate. Final nozzle
travel accounts for expected angular drift. Reaching the controller's
existing impulse precision counts as completion only if the physical
flight also reports a bound orbit clear of the surface or atmosphere.
Residual body spin can remain after a gimbal-only cutoff. Other
payloads can miss the intended height or exhaust their propellant.

## Seven-part return vehicle

Choose **Design library → Courier** in the vertical bay. The initial
workshop still opens Spire. Both examples use the same seven positions.
Courier substitutes the lighter Bunk capsule. The recipe in attachment
order is shown below.

| Part | Mount | Stage |
| --- | --- | --- |
| Bunk | Root capsule | 0 |
| Veil 400 | Top of Bunk | 0 |
| Drum | Below Bunk | 0 |
| Kite | Below Drum | 1 |
| Fallow 160 | Below Kite | 1 |
| Cask | Below Fallow 160 | 0 |
| Towline | Below Cask | 0 |

Full tanks put Courier at 29,931 kg on the pad and 6,901 kg with the
lower stage removed. The lighter capsule leaves more propellant for
the return transfer. These are sample vehicles using existing parts
and ordinary fuel flow. Neither the name nor the recipe grants any
special capability.


## Flying the route

This is one reproducible sandbox trip. The timings describe a particular
flight with the standard solver and full tanks. Other craft, burns or launch
epochs may follow different paths. Check the live orbit and the rehearsed
fuel balance before committing each leg.

1. In the vertical bay open **Library**, choose **Courier**, save the
   design and select **Roll out**. Start **Guide to orbit** with the
   150 km target. Pause and advance through the planned launch. The
   test reaches 420 seconds after launch before looking for a transfer.
2. Open **Map → Open atlas → Transfer**, select Skein and set a 120 km
   destination orbit. Choose **Find transfer window → Fly rehearsal**.
   Inspect the fuel estimate and predicted orbit. **Review burns → Use
   both burns → Arm schedule** enables the maneuver pilot. Return to
   flight and advance through capture. The test allows another 4,500 s
   after the predicted arrival for the pilot to finish and coast.
3. Press **L** from flight. Enable **Secure on contact**. Leave the site
   free and choose **Rehearse**. Inspect the predicted touchdown speed,
   then **Use burns → Arm → To contact**. Advance another three seconds
   and check that the restraint has engaged.
4. Back in flight press **H**. Enter a 120 km height and 90° bearing
   or select east on the compass. **Guide to orbit** arms the computer
   while paused. Advancing time starts the launch. The test advances
   33 s from the secured state before selecting **To insertion**, then
   advances 14 s through the burn. Verify the orbit before leaving.
5. Press **H** again to return to flight. Repeat the atlas rehearsal
   and burn sequence, this time choosing Vela at 150 km. Verify the
   measured apsides after capture. The test coasts one more full orbit
   and reloads the save.

Press **Space** to play or pause. **W/S**, **A/D** and **Q/E** control
pitch, roll and yaw. **X** cuts power and **Z** requests full thrust.
**Manual control** interrupts active guidance. The interval field uses
seconds. Enter or Escape leaves a text field without commanding a motor.
The compass accepts clicks and dragging. The cyan arrow shows the
requested direction, then the instantaneous tangent of the stored plane.
The hollow amber arrow shows measured heading relative to the moving
surface. It disappears when the ground track has no direction.

The orbit display compares the current specific orbital energy with
that of the target circle. Both are inertial values in kJ/kg. The ideal
transfer is the norm of the difference from the current velocity to the
departure tangent, plus the circularization impulse at the other end
of the ellipse. It omits aerodynamic and steering losses, burn duration
and engine spool time. Surface assist is the signed projection of the
rotating ground's velocity onto the intended tangent. The flight's
propellant total includes the separated stage. The Δv reading uses only
the active engine group.

## Reference flights

These are observations from the standard 120 Hz sandbox, rounded for
display. They illustrate the difference between selecting a plane and
flying it under finite thrust. The launch conditions are test inputs.
Players remain free to choose other hardware and trajectories.

* A Spire departure from Vela at 30° bearing and 150 km target reached
  149,989 × 150,026 m at 60.017° inclination. The compass prediction
  was 60°. The northbound and westbound launches reached 90° and 180°.
  Each retained the first stage as a separate body after release.
* Courier reached Skein at 120,139 × 120,149 m. The free landing made
  contact at 0.275 m/s and left 1,085.91 kg aboard. The eastward return
  reached 120,009 × 120,009 m around Skein with 613.65 kg left.
* The rehearsed return to Vela reached 150,324 × 150,328 m with
  39.42 kg remaining. Seven scheduled maneuvers had completed. The
  flight kept the same propellant through another full revolution.

Run the focused checks with `python3 tools/check.py --suite NAME`.
The geometry, authority, saved flights, design records and accounting
are covered by `relaunch_heading`, `relaunch_authority`, `relaunch_frames`,
`courier` and `relaunch_readings`. The two player journeys are
`relaunch_controls` and `return_day`. The second starts the game seven
times with a shared private profile. It resumes after capture, on the
secured surface, during launch, during insertion, before the homeward
transfer and in stable orbit around Vela. The seventh session exercises
the optional recovery described below. Add `--rendered` for display
checks and images.

## Optional Vela recovery

Players can stop after capture and remain in Vela orbit. The last phase
of the regression continues from that checkpoint after one full orbit.
It exercises atmospheric entry, parachute drag, contact and two save
restores. The previous checkpoint is still available under **Load backup**
immediately after the first save of the recovered vehicle.

In **Burns** add a tangential maneuver of −68 m/s for 30 seconds from
the current vessel time. Leave the other components at zero. Arm and
advance 70 seconds. Verify a periapsis inside the atmosphere and arm
**Secure** for contact. The **H** page can show altitude and advance
time during entry. Return outside for the Mach readout. Select **Chute** on the
subsonic descending pass near the ground. After contact, confirm the
restraint is engaged and use **Cut chute** to close the canopy.

At the observed attitude the upper stage skipped back up after entry.
Using the time of a different trial would have opened the parachute
at 61 km while still above Mach 9. The example instead checks the
altimeter in 30 s steps, decreasing to 10 s below 2.4 km. It aims to
deploy at or below 1.2 km while descending subsonically. These timings
and altitudes are inputs to this test flight. They do not restrict
player actions.

The completed trial opened the canopy at 770 m and 72.22 m/s.
After inflation, airspeed was 6.36 m/s. At T+36,349.508 s the vehicle
made contact at 6.09 m/s with 11.45 kg left. Both speeds agreed within
one percent with the local steady drag balance v² = 2 mg / (ρ Cd A)
using the installed Veil and measured density. Body drag and the density gradient cause
small deviations. Heat and structural calculations in this sandbox
are diagnostic. This trial establishes no thermal survival rating.

The recovery check compares propellant loss against the burn receipt
and all mass against the original 29,931 kg including the booster.
It matches the contact event to the restraint tick, verifies the
closed canopy after one more physical tick, then saves. Loading the
backup must return the exact orbital state. Restoring the current
save must reopen the recovered vehicle.

Run both forms of the complete journey with a display available for
the second command. The timeout option matches the project CI setting.

```bash
python3 tools/check.py --suite return_day --phase-timeout 0
python3 tools/check.py --suite return_day --rendered --phase-timeout 0
```

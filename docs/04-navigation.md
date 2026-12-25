# 04 · Orbital navigation, time and docking

**M1 demonstration.** Close the last kilometre under manual control with a real braking decision. In M2 and M3, make the orbital planner describe the same future that the flight solver produces within its published assumptions.

## NAV-01 · First Freight as a numerical reference

Vela has a proposed reference radius of 1,600,000 m and a gravitational parameter of 24,000,000,000,000 m³/s². Surface gravity is 9.375 m/s². Use circular, coplanar orbits with centre distances of 1,800,000 m and 2,400,000 m. Ignore air, moons and finite burn time in this fixture. A 1,300 kg tug loads 200 kg of filters and carries 300 kg of propellant. Effective exhaust speed is 3,200 m/s. Maintain a 20 kg reserve.

For a two-impulse transfer, the ellipse has a semimajor axis of 2,100,000 m. At either endpoint compute ellipse speed from the square root of μ times (2/r − 1/a). Subtract inner circular speed at departure. Subtract ellipse speed from outer circular speed at arrival. Travel time is half the ellipse period. Start the receiving port ahead by half a turn less its own orbital rotation during that time.

- First burn adds **252.116575 m/s**. The target starts **32.672240°** ahead.
- Coast for **1,951.520842 s**. Both objects arrive at the opposite end of the transfer at the same time.
- Second burn adds **234.577441 m/s**. Remaining propellant is **46.036849 kg** before unloading. It comes from multiplying the loaded mass by exp(−total velocity gain / exhaust speed) and subtracting the 1,500 kg nonpropellant mass.
- The exact encounter is a teaching simplification. M1 begins from a separate offset fixture. A free-flight interception must never spawn two solid vessels in the same position.

## NAV-02 · Map and manoeuvres

Pan and zoom from local range to the system. Search by body, craft, port, objective or hazard. Focus a target without changing command authority. Draw the flown path, current coast and proposed paths with distinct stroke patterns. Mark low and high points, plane crossings, eclipses, atmospheric entry, predicted impact, closest pass and transitions between dominant bodies. Hide undefined angles for circular or equatorial orbits. Show escape direction on open paths and never display a fictitious return time.

Create a burn by selecting a future point or entering an epoch. Resolve velocity changes along track, normal to the plane and along the remaining perpendicular axis. Label the basis, including whether the first axis follows instantaneous velocity or local horizontal. Allow numeric increments, dragging, undo, multiple burns and a saved alternative. Show elapsed time, relative speed, miss distance, fuel cost and reserve after each step.

Convert ideal impulses to a thrust schedule with changing mass and pointing time. Centre the initial guess around the selected epoch and iteratively minimize terminal velocity and position error. Mark infeasible burns and distinguish fuel shortage, weak thrust and insufficient slew time. When the player burns early or late, preserve the original plan as an overlay and recompute the remaining encounter from measured state.

## NAV-03 · Coasts, switching and high time rates

Use a two-body universal-variable propagator for quiet coasts. Bound solver iterations, handle near-parabolic cases and fall back to smaller bracketed time intervals with a diagnostic on failure. The first accessible multi-body approximation changes primary at authored influence boundaries. At the event epoch transform position and velocity through a common inertial frame. Use hysteresis to avoid repeated changes. Preview the approximation in the map. Validate close flybys with a higher precision numerical reference before considering broader gravity models.

Maintain one world clock. Inactive craft still reach burns, sunlight changes, resource exhaustion, terrain crossings and encounters. Use conservative swept bounds to find possible intersections, bracket the earliest crossing and refine the event time. End analytic coast before thrust, contact, atmosphere, nearby traffic or active joints. Promote interacting craft together. An event inside a requested jump stops the jump before an irreversible action and offers a decision.

Settled surface objects retain a body-fixed anchor and support state. On activation restore surface rotation velocity before resolving contact. A parked rover must not slide because the player switched cameras. Require quiet motion and a safe distance margin before returning to analytic propagation.

## NAV-04 · Manual approach

Start 1,000 m along a port's outward axis with 2 m/s closing speed and an aligned tug. Use a target-relative display with range, signed closure, lateral displacement, angular error and estimated stopping distance. Approximate straight-line braking distance as speed squared divided by twice available deceleration, plus latency travel and clearance. At 2 m/s and 0.1 m/s² it takes 20 m before margins. The interface must warn before that point. Include target rotation at the actual port.

1. Request a berth. Reserve a compatible port and its approach corridor. On rejection show occupancy or incompatibility and allow a holding point.
2. Enter the final 50 m below 1 m/s. Advise a retreat on excess speed. A marked escape direction always remains visible.
3. Permit soft capture only with port separation at most 0.25 m, lateral offset at most 0.08 m, opposing axes within 3°, total relative speed at most 0.20 m/s, angular rate at most 1°/s, valid clearance and inward or zero closure. Test equality and just outside every threshold.
4. Dampen relative motion through a limited joint for two continuous seconds in tolerance, then lock. Break out on excessive force or abort. Conserve combined momentum and account for dissipated energy. Keep cargo lines shut until lock is confirmed.
5. Undock by ending transfers, closing conduits, releasing the edge and applying equal and opposite separation impulses. Inhibit recapture until physically clear. A save in soft capture includes elapsed dwell and both port IDs.

**Proof.** Run a successful manual trace, an excessive-speed bounce, a lateral near miss and an abort one tick before lock. Save and reload at each transition. Show one lock event and at most one payment per manifest. Compare accelerated and ordinary coasts across a target change, an eclipse and a crossing whose endpoints lie outside the hazard.

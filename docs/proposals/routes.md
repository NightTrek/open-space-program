# Meridian voyages

**Pending human review.** These fictional orbital elements, carrier and lander are playable examples for NAV-03 and FIELD-01. They introduce no progression requirements, fuel reserves, route counts, unlocks or prices. The player can fly local missions without any route. The transfer solver describes a specific family of trajectories. A failed solution describes the limitations of that family and the available hardware.

## Endpoints

| Body | Parent | Radius (m) | Gravitational parameter (m³/s²) | Parent orbit radius (m) | Initial angle (rad) |
| --- | --- | ---: | ---: | ---: | ---: |
| Star | — | 240,000,000 | 1.6 × 10¹⁸ | — | — |
| Vela | Star | 1,600,000 | 2.4 × 10¹³ | 20,000,000,000 | 0 |
| Skein | Vela | 300,000 | 1.35 × 10¹¹ | 6,800,000 | 1.5 |
| Orra | Star | 650,000 | 7 × 10¹¹ | 25,000,000,000 | 0.76 |

All body orbits are circular and coplanar. Longitude increases counterclockwise from inertial +X. Motion is evaluated at absolute campaign seconds. The route and surface share Skein's radius and gravity. Low parking orbits lie 30 km over Skein and 100 km over Orra. A return targets the actual departure radius over Vela.

## From the deck to another world

`Route.carrier("filters")` produces a normal yard blueprint with an Anchor and Cistern, Towline and Cask, Kite and Drum, then Wren and Drum. At a 150 km launch target, try the optional lander with 600 kg dry and 640 kg propellant to include a 200 kg shipment. At a 200 km target, try Orra with the cargo and no lander. The tests launch the vehicles through atmospheric flight and exercise a return on the remaining fuel. A heavier manifest can exhaust a stage before reaching orbit. The solver shows the available velocity change and shortfall.

```gdscript
var route := Route.new()
var ship := Vehicle.new()
ship.configure(Route.carrier("filters"))
route.fit_lander(ship, 600.0, 640.0)
ship.command("launch")
ship.advance(1500.003)
var proposal := route.preview(ship, "skein", 1500.003)
if proposal.ok and route.begin(ship, "skein", 1500.003):
    route.advance_to(ship, proposal.arrival_s)
    if route.descend(ship, 300.0, 200.0):
        route.advance_to(ship, route.state.plan.arrival_s)
```

This single-ship example omits the surrounding campaign clock. In a fleet, advance every vessel, port and external system to the same epoch. While `active()` is true use `advance_to(ship, epoch_s)` in place of the ordinary vehicle advance, including during parking and surface operations. It updates the live ship's clock, propellant and inertial coordinates relative to Vela. Use route positions for local telemetry and maps while away. At Vela capture, the ordinary flight solver resumes with the remaining stages, payload, altitude and orbital speed. Jumping beyond arrival continues the captured circular coast. For a surface handoff the caller should stop at the crossing to give the local solver its own time.

## Flight model

A proposal first prices a trim from the current velocity to the prograde circular speed at the measured radius. A Hohmann half ellipse joins actual influence boundaries rather than planet centres. Each child boundary uses the Laplace radius `a (μchild / μparent)^(2/5)`. For each trial crossing, subtract the child's inertial velocity from the parent ellipse velocity. With relative speed v at radius R, the local periapsis speed at radius r follows from `vp² = v² + 2 μ (1/r − 1/R)`. The local tangential component at the boundary is `r vp / R`. Its radial component has the outgoing or incoming sign. Rotate those components into the relative velocity direction and iterate the intersection angle. Tests check both position and velocity at each frame change. The iteration uses a 10⁻¹⁴ radian numerical convergence target and a 64-iteration nonconvergence diagnostic. No time spent in the encounter arcs is discarded.

Solve the relative phase at the first viable departure. For the planet route, the parking craft must also reach the escape periapsis at the right epoch. A slightly longer-period ellipse uses complete orbits plus a final circular coast. The ledger pays both phasing burns. The optional fourth preview or begin argument skips complete future alignments. Calling `cancel(ship)` during a Vela wait returns control with the actual trajectory and spent fuel. At Orra an unfinished phasing loop completes its return to the port radius and pays for the brake. After departure the current solver plans the next return from a captured orbit. A direct mid-flight diversion would require a new intercept solution.

For the 150 km circular reference, the Vela–Skein transfer costs about 948.46 m/s at Vela and 329.82 m/s at Skein, with 6,606.56 seconds of flight. The Orra comparison costs about 1,538.93 and 469.26 m/s respectively before phasing, with 8,842,114.92 seconds of flight. The starting angle sets the wait. General N-body perturbations, inclination, rotation, local traffic and collision avoidance are outside this model. Orra is represented by a trading orbit. A physical port rendezvous there is a separate navigation task.

Interbody burns are ideal impulses. Each stage supplies `ve ln(m0 / m1)` with its actual remaining propellant. Empty stages separate when needed. The mass record distinguishes consumed fuel and discarded material. Burn time at rated thrust is reported to identify where a later finite-burn correction matters. No fuel is supplied by the route or restored by cancellation.

## Cargo and surface handoff

The optional fitted lander adds its mass to the physical vehicle while leaving the blueprint unchanged. The ordinary lander example uses 600 kg dry and 520 kg fuel. Its 4,500 N engine has effective exhaust speed 3,200 m/s. An additional 120 kg of fuel supports the sample cargo journey. `descend(ship, span_s, cargo_kg)` moves the attached hardware, fuel and selected freight off the carrier. The carrier keeps orbiting independently. The final state is 90 m above datum at −5 m/s, with no horizontal velocity. Initialize the surface controller with `state.lander.dry_kg` and `state.lander.fuel_kg` at this crossing. The dry figure includes detached cargo. `detached_cargo_kg()` describes separation until the next handoff. The surface and exchange must account for subsequent cargo changes.

The powered descent and ascent use a cubic radial trajectory and a linear angular-speed ramp. Required acceleration includes local gravity and rotational terms. Integrate its magnitude with 16-point Gauss–Legendre quadrature to charge propellant. A 33-point peak thrust estimate checks the profile against the engine rating. This is a feasibility estimate. It is not a continuous proof of optimality or thrust margin. The player can propose another duration. The site sits at the end of the selected descent in this non-rotating planar model. A fixed geographic launch azimuth and 3D terrain approach would require a separately targeted descent.

At upward handoff call `ascend(ship, dry_kg, fuel_kg, vertical_mps, altitude_m, horizontal_mps, east_m, span_s, cargo_kg)`. Supply the actual dry figure including returned cargo and samples, excluding deployed hardware. The ascent intercepts parking altitude, then flies a phasing ellipse to meet the moving carrier. The period and number of loops follow from the angular gap, remaining fuel and local sphere. The carrier regains the actual returning mass only at rendezvous. `lander_kg()` excludes cargo after reattachment so the exchange can count its freight once. The normal attached payload equation is pod dry mass plus current freight plus this getter. During detachment include only freight that remained on the carrier.

## Data and verification

`preview`, `preview_descent` and `preview_ascent` report feasibility, duration, remaining propellant and velocity budget without changing a ship. Read `state.phase`, `state.leg`, `state.plan` and `time_left()` while active. Use `Route.ephemeris(body, epoch_s, frame)`, `Route.sample(plan, epoch_s, frame)`, `position(epoch_s, frame)` and `carrier_position(epoch_s, frame)`. Position and velocity components use the requested inertial origin, defaulting to the star. Radius, altitude, speed and radial and tangential velocity use the active primary for the craft. During descent and ascent, position follows the lander while carrier position follows the parked vessel. The surface controller owns local motion between those legs.

`snapshot()` stores one original vehicle, route status and active instruction for an unfinished leg. `restore(data, ship, epoch_s)` checks their consistency and recomputes the flight before activation. Stable arrivals save compact parking and lander records. The fleet still validates the exchange, manifest, surface and vessel together. Persist with full JSON numeric precision. A one-interval binary64 rounding difference at a reconstructed event boundary counts as the same instant for both its burn and its state transition. A replay is a consistency check without protection against a wholly fabricated alternative history.

Run `godot --headless -s tests/routes.gd`. The suite covers two real atmospheric launches, analytic orbital invariants, future windows, stale and cancelled commands, local and stellar frame transitions, payload transfers, field mass accounting, stage changes and checkpoint replay during each leg. It compares a single long advance with split advances and checks an ordinary Vela recovery. The standalone surface fixture accounts for cargo, rover, beacon, sample and propellant changes at the external solver boundary.

# 05 · Worlds, crews and field operations

**M3 destination test.** A survey team leaves Vela, maps a landing ellipse, descends to an unpowered station, repairs a relay, extracts a core and returns it. A second flight can rely on the relay and encounter the tracks, stores and instruments left by the first.

## WORLD-01 · Destinations designed around decisions

- **Vela**, the ocean home world, tests atmospheric ascent, weather forecasts, recovery at sea and moving launch sites. A fast equatorial departure saves fuel. A high-latitude deck serves inclined mapping flights.
- **Skein**, a rough airless moon, has long shadows across bright salt canyons. Landing near ice reduces cargo demand but forces a power plan for darkness. Its first staffed site can use imported supplies throughout.
- **Orra**, a distant planet with thin air, makes a parachute useful but insufficient for heavy cargo. A plateau has short ground routes and less atmospheric braking. A basin permits more braking but requires an overland haul. Orra is the M4 route destination.
- **Drifting bodies** use seeded orbits and finite deposits. Detect them by survey coverage, refine their orbits, attach a tracking tag or redirect a small consenting mission target. A captured mass changes handling and consumes real impulse.

Author a parent hierarchy with epoch, gravitational parameter, reference ellipsoid, spin axis, rotation rate, ephemeris, atmosphere, material map, hazards and reproducible terrain seed per body. Validate parent cycles, intersecting spawn surfaces and discontinuous profiles. Compute calendars and light direction from the same world clock used by solar power. Show remaining darkness in ordinary seconds as well as local days.

## WORLD-02 · Terrain and local travel

Generate a continuous reference surface from a versioned height field. Use nested collision patches with overlapping edges. Load and validate the next patch before releasing the old collider. A rendering detail change cannot lift a lander. Anchor buildings in body coordinates with a local tangent frame and check slope, ground bearing, clearance and sun exposure before committing construction.

Offer a descent instrument with radar altitude, vertical and horizontal surface speed, slope, predicted footprint, fuel-to-hover and braking reserve. Distinguish height over terrain from reference altitude. If the terrain tile is unavailable, mark the prediction uncertain and slow time before contact. On touchdown classify stable, sliding, tipping or broken from support contacts and motion.

Rovers expose motor torque, traction, steer angle, brakes and differential drive. Use wheel loads, slip and soil friction to limit acceleration. A powered winch can right a stuck vehicle only if its anchor is secure. A surface route gives distance, peak slope and estimated energy. The player can drive manually or pause a proven route at new terrain hazards.

## CREW-01 · People and equipment

Each person has a unique ID, current seat or exterior pose, qualifications, condition, available shift, suit supply and personal equipment. A crew transfer reserves a destination seat and verifies an open pressurized path. A closed hatch cancels the request before movement. A specialist speeds work or expands the supported repair list. Basic rescue remains available to a novice.

For an exterior trip, check hatch clearance, pressure, suit charge, tether option and return reserve. Support walking in local gravity, handholds, ladder transitions, a limited translation pack, carrying a sample case and attaching a repair kit. Disembarking transfers mass from ship to suit. A moving hatch imparts its point velocity. Boarding reconciles inventory and cannot duplicate the actor.

Use a selectable endurance model. In expedition mode, consume oxygen, power and scrubber capacity by crew count and duty cycle. Show earliest depletion, reserve policy and credible safe havens. Enter emergency rationing before incapacitation. A rescue ship can bring compatible supplies, tow the craft or evacuate people. Rehearsal permits immediate reset. The campaign retains consequences and allows a separate recovery branch.

## SYS-01 · Power, signals and science

Allocate generation and battery output to priority tiers. Life support and command precede science and industrial loads by default. Share equally ranked deficits by requested fraction. Charge from the surplus within battery limits and record curtailed production. Find the exact depletion event during a long coast. A 36 kJ battery supporting a 100 W load with no generation lasts 360 s.

Build relay edges from unobstructed line of sight, compatible frequencies, antenna pointing, power and range. Select a path by earliest usable delivery and break ties by stable ID. A blocked link queues data without consuming extra copies. Optional light delay schedules remote commands with a validity interval. A missed window cancels stale commands. An autonomous controller may finish an approved sequence while disconnected and must enter the configured safe mode afterward.

Record observations by instrument calibration, body, site, time band, method and provenance. Distinguish a transmitted measurement from a physical specimen. A sample case has mass, seal condition and custody. Award discovery once per novel finding and reward repeat observations only for explicitly useful time series or improved accuracy. Remote data can reduce landing uncertainty. Returned samples can validate extraction recipes.

## FIELD-01 · Acceptance expedition

Begin with one sealed sample case and two occupants. Deploy a relay, enter shadow, disconnect the antenna during transmission, then restore power. The queued measurement arrives once. Save while a person is outside holding a core. Reload with a different camera and recover the same person, case and core. Drive across a terrain boundary while changing detail quality. Require continuous contact and no spurious impulse.

Repeat with an obstructed hatch, a dead rover, a relay behind the horizon and a missed sunrise alarm. Each fault must have an explicit recovery action. End the mission with a mass ledger, unique crew locations, the service status of the repaired relay and an observation log usable by the next expedition.

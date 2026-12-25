# Separate propellant feeds in the assembly bays

**Human review pending for M9-02.** These are original, adjustable game data for Vela. The example ratings, loads, balance and interface are open to revision. There is no proposed limit on construction, tank combinations, flight time, ignitions, vehicle count or progress. A craft with a missing feed can still roll out. It carries the unused mass.

## Hardware choices

The workshop offers the following families. A diameter label such as 160 means a nominal 1.60 m mount. Equal labels on the engine, fuel tank and oxidizer tank give a balanced full load. Other combinations work at their actual fills. A tank attached through an open connection supplies any compatible motor in that region.

| Motor | Loads by mass | Character in flight | Matched examples |
| --- | --- | --- | --- |
| Bellvine | 1 ethanol to 4.5 nitrous oxide | Quick response, small back-pressure loss and lower vacuum efficiency | 125, 160 |
| Cinderleaf | 1 ethanol to 1.5 liquid oxygen | More deck thrust at 160 and a moderate response time | 125, 160, 225 |
| Highwind | 1 propane to 3 liquid oxygen | Slower response, larger pressure loss and the highest vacuum efficiency of these three | 125, 160, 225 |

Densities in kg/m³ are 790 for ethanol, 510 for propane, 1,140 for oxygen and 760 for nitrous oxide. These rounded liquid-state examples serve only to report nominal occupied volume. The tank envelopes, dry masses, capacities, engine curves, mounts and colours in `core/parts/paired.gd` are invented illustrations for the game. There is no boil-off, mixture adjustment in the motor, pressure decay, slosh, pump electricity draw or temperature-dependent phase change. The effect of start and stop on mass flow is modelled.

Historical dual-compartment packs retain their original metered outlets. A Drum still feeds a Kite. It cannot deliver oxygen alone to a Highwind. Jet fuel, monopropellant and solid grain have the same identities as before. Fallow release collars separate feeds. Flume collars let propellant pass through until physical release. A disabled tank retains its contents and closes its own outlet. Detaching parts divides the graph. Every tank and its residual mass travel with exactly one body.

## Try it in the sandbox

1. Choose **New rocket** and place a Wayfinder pod. Open **Engine sets** in the parts catalog. Select **Cinderleaf 1.60 m**. The catalog now shows the two separate tanks and the motor in assembly order. Attach each one below the last part. The set is a filter, so the pilot can still choose other parts and sizes. **Browse all parts** clears the filter.
2. Select **Ethanol 160** in Assembly. In **Adjust**, set fuel fill to 50% and apply. Leave oxygen at 100%. The design now carries 600 kg of ethanol and 1,800 kg of oxygen. **Flight estimates → Propellants** predicts that at full flow ethanol lasts 30 seconds, leaving 900 kg of oxygen. Use **Specs** to compare deck and vacuum performance or check each component's mass flow.
3. Roll out, command full throttle and stage. Advance five seconds. Under **Sensors → Propellants**, compare **All stores** with the connected tanks on the Cinderleaf. The inventory includes sealed and isolated stores. A motor shows only the tanks feeding its own outlets. A hard cut stops both flows. Returning to full throttle restarts the motor. Once the ethanol runs out, the motor stops and the extra oxygen stays aboard.
4. To fly the staged example, start again with a pod. Attach the **Highwind 1.60 m** set, then change the motor to stage 1 in **Stages**. Add a **Fallow 225** release collar on stage 1. Below it, attach the three **Cinderleaf 2.25 m** parts with the lower motor on stage 0. Keep full tanks. **Guide to orbit** at the default 150 km target flies the lower stage, drops it, then uses the propane upper stage for ascent and insertion.
5. Once Waypost is coasting in orbit, pause near T+605 s. Press **N** to open Burns. Schedule T+680 s with 40 m/s tangential, zero outward and 9 m/s normal. Apply, set a 100 s forecast and choose **Rehearse**. To fly it, arm the schedule, choose **To next burn** and advance. Save during the burn to try restoring with the motor partially open. **Results** shows the delivered velocity change and propellant cost.

The additions are eight motors, eleven single-species tanks and three release collars. The original 460 catalogue entries remain available. The optional propellant filter in `Catalog.search` still matches legacy packs by identity. Filtering by a separate-feed motor profile now returns matching tank species as well. Filtering by a pure species includes motors that accept it. `Catalog.compatible` tests one connection at a time. Every named feed has to be present for that motor to deliver thrust.

## Physics and records

`core/propellants/mixtures.gd` owns the names and mass fractions. `core/propellants/feed.gd` collects eligible requests within each physical region. The solver reserves all required species together. A missing component stops that motor without charging the other tank. If several motors use one species, the earliest shortage across all requests ends the current interval. Equal-priority tanks contribute in proportion to their remaining mass. Motors that still have all their feeds continue through the rest of the tick. The depletion time is found by bisecting the integrated demand down to floating-point resolution.

The original pressure curves interpolate between vacuum and 101,325 Pa. Thrust is the interpolated rating times spool fraction q. Spool approaches the pilot demand exponentially, with a time constant in seconds specific to the model. At partial power the mass flow in kg/s is the full rate multiplied by q × (1 + k × (1 − q)). The dimensionless losses k are 0.045 for Bellvine, 0.095 for Cinderleaf and 0.18 for Highwind. The model integrates q and q² over the actual interval. It charges for the start and the decay. A hard cut immediately resets spool. These motors can restart from zero throttle. Specific impulse in seconds is thrust divided by flow and by 9.80665 m/s². Older motors retain their exact prior pressure and spool arithmetic.

For intervals shorter than 0.001 spool time constants the same integral uses a series around the initial spool to avoid subtracting almost equal numbers. This preserves fractional consumption for extremely small residuals. The display treats projected depletion times or mass budgets within a relative 10⁻¹⁰ as tied. This presentation convention has no effect on flow, impulse, cutoff, time advance or saves.

The flight estimate uses full command at fixed pressure from the beginning of each event. It stops at the first feed depletion and removes detached bodies before estimating the next event. The maneuver budget counts shared species only once and lets other motors continue at rated flow as each blend runs out. Unequal start transients and changing atmospheric conditions can shift actual cutoff and velocity. `Craft.propellants()` returns detached current measurements, including all onboard species, instantaneous chemical flow, each motor's reachable tanks, missing inputs and the rated time to the next depletion. The usable mass for an individual motor assumes it has those tanks to itself. Do not add these per-motor amounts to obtain a vehicle total.

The burn planner's immediate estimate uses the active motors' full-power exhaust speeds and an instantaneous change of velocity. The separate finite rehearsal turns and throttles a detached craft on the flight clock. Its trace reports the incremental `fuel_kg` and `impulse_ns` over the simulated interval, plus `propellants` at the end. On a rehearsal starting during a burn, these interval values omit what the pilot has already spent. The maneuver receipt still covers the whole burn. Neither forecast draws down the live tanks.

There is no second stock ledger to migrate or restore. A separate tank is a new stable catalogue ID with one existing workshop fill fraction and one existing rigid-body residual in kg. Older blueprints, reference flights and `vela-rigid/1` saves use the identity migration. No fields are added to either save. The legacy reader for snapshots before optional instrumentation remains active. A rollback can remove the additional shelf choices while retaining the ID definitions and solver for any saved craft that used them. Removing those definitions too would leave those designs unreadable by the older build.

## Review and evidence

An alternative is to leave all tank sets sealed as before. That makes construction simpler and removes the ability to tune residual mass or share an oxidizer between fuels. Another option is a future version with separately routable outlets on existing tanks. That would require a versioned save migration and explicit review of which older vehicles gain new routing options. Human decisions on these trade-offs remain open.

Run `python3 tools/check.py --suite propulsion` for the analytic references. They cover pressure and part load, limiting either component inside a tick, shared and split feeds, mismatches, isolation, interrupted flight, hard cut and restart. The 30, 120 and 144 Hz cases use 6.25 kg of usable mixture and independently calculate cutoff from the spool integral. The legacy measurements were taken on the unmodified solver at three seconds for Spire and Swift. The fixtures have no random seed.

Run `python3 tools/check.py --suite propellant_day` and `python3 tools/check.py --suite paired_orbit` for the playable journeys. Add `--rendered` to capture views. Both use the normal mouse and keyboard controls and resume saved workshops in fresh processes. Daybreak runs the deliberately unbalanced Cinderleaf example. Foxglove isolates and reconnects a nitrous tank, then takes off on a Bellvine. Waypost carries propane above the collar and ethanol below it. An example run released the lower stage at T+100.4 s, reached an orbit of about 147.71 by 148.42 km and retained 929.01 kg of balanced propane and oxygen. These measurements describe the example vehicles only.

Waypost's 41 m/s orbital maneuver gave an ideal cost of 24.96 kg. The physical rehearsal accounted for steering, spool response and partial-power losses. It predicted 27.92 kg and 87,943.13 N·s. The same burn after a save at T+680.375 s delivered those values and the same three inertial velocity components. The final orbit was about 148.17 by 225.54 km at 0.138° inclination.

Run `python3 tools/check.py --suite paired_burn` for independent comparisons of the three motor families in vacuum and near deck pressure. The fixtures omit contact, drag and gravity to isolate pressure response. They compare the analytic cold start with both the rehearsal and flight. A Cinderleaf with only 2.5 kg of ethanol and 1,800 kg of oxygen runs out after drawing 6.25 kg combined. Rehearsing the remaining burn after a restart preserves the unused 1,796.25 kg of oxygen. Another ignition attempt produces zero impulse.

## Visual identification for review

Both assembly bays and the flight view use the same original part models. **Specs** lists the marks that appear on the tanks. A single amber **ETH** band identifies ethanol and a green **PRO** band identifies propane. The oxidizers carry two additional narrow stripes around the central mark. Blue **LOX** means liquid oxygen and lavender **N2O** means nitrous oxide. Each engine has a pair of coloured inlet marks that match its two tanks.

| Motor | Visible fittings | Exit radius as a fraction of mount radius | Skirt height as a fraction of part length |
| --- | --- | --- | --- |
| Bellvine | Pressure bottles and a short teal skirt | 0.68 | 0.453 |
| Cinderleaf | Finned electric pump housings and a steel skirt | 0.82 | 0.559 |
| Highwind | Turbine covers, return pipes and a long graphite skirt | 0.95 | 0.678 |

These proportions are proposed art choices. The plume starts at the illustrated outlet and takes its width from the opening. The centre, catalogue dimensions, mounts, mass distribution and thrust calculation are unchanged. Picking uses the visible triangles. The support frame, pipes, stencils and stripes are part of one indexed surface per model. The studio cache shares it across installations and previews. Across one copy of each of the 19 models the new geometry has 69,222 vertex records and 50,024 triangles. The previous generic models had 155,532 records and 51,844 triangles. Reverting the art to the generic drive shapes would leave the physics and saved vehicles intact.

Run `python3 tools/check.py --rendered --suite paired_geometry` for comparison views of the three motors, tank bands, nozzle interiors and a firing engine. Find `paired_motors.png`, `paired_stripes.png`, `paired_nozzles.png` and `paired_powered.png` in `reports/rendered-paired_geometry.images/`. The suite also checks picking, sharing, dimensions, the plume radius and separation from the physical vehicle. Human review of silhouette and marking choices remains open.

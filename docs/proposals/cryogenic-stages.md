# Cryogenic launch and transfer stages

**Human review pending for M9-08.** These are original, adjustable examples for Open Orbit. They extend [the separate-feed model](propulsion.md). Names, balance, performance and presentation remain open for review. There is no proposed restriction on ignition count, vehicle size, mission length, destination or choice of parts.

## Hardware

Each family has 1.25, 1.60, 2.25, 3.20 and 4.80 metre mounts. A matching pair of full tanks supplies a complete load. The five oxygen tanks carry 600, 1,800, 6,000, 21,600 and 72,000 kg in that order. The three smaller sizes are the same parts available with Cinderleaf and Highwind. Any size works through a connected, enabled outlet. The existing sealed hydrogen and methane packs remain available to their original engines. Their oxidizer stays inside the pack's own metered supply.

| Motor | Loads by mass | Role in the example | Vacuum exhaust speed | Part load loss coefficient |
| --- | --- | --- | --- | --- |
| Sundew | 1 liquid hydrogen to 6 oxygen | Long burns in thin air or vacuum | 4,440 to 4,550 m/s | 0.128 |
| Juniper | 1 liquid methane to 3.2 oxygen | Lift off with a heavy stack or carry a compact transfer stage | 3,520 to 3,620 m/s | 0.068 |

The game uses 70.8 kg/m³ for liquid hydrogen and 423 kg/m³ for liquid methane to show nominal occupied volumes. The larger hydrogen tank reflects its lower density. Insulation is part of the stated dry mass and dimensions. Stores retain their loaded inventory indefinitely while the engine is off. There is no thermal loss model or hidden time limit. Mount, dry mass, full load, spool, gimbal, pressure and length data live in `core/parts/cryogenic.gd`. The two families use the same pressure and integrated partial-throttle model as the other separate feeds. The cycle names describe appearance and performance choices for a game.

## Build and fly Alder

1. Select **Vertical bay → New rocket**. Name the vehicle Alder. Search for Wayfinder and place that pod first.
2. Open **Engine sets**. Compare deck thrust, vacuum thrust or vacuum specific impulse (Isp). Choose the Sundew rating under **2.25 m**. The shelf now contains three parts. Attach Hydrogen 225, Oxygen 225 and Sundew 225, in that order, below the pod. Use full tanks.
3. With Sundew selected, open **Stages** and press **+** to move it to stage 1. Go back to **Attach**, clear the search and attach a Fallow 320 collar below the motor, also on stage 1.
4. Choose Juniper under **3.20 m** in **Engine sets**. Attach Methane 320, Oxygen 320 and Juniper 320 below the collar on stage 0. The collar keeps the two oxygen supplies apart. It leaves with the booster when Sundew takes over.
5. Open **Flight estimates → Vacuum Δv**. Check the two rows below. Hover over the kg values for the composition. Close the panel, **Save design**, **Save**, then **Roll out**. Choose **Guide to orbit** at the default 150 km.
6. In flight, open **Sensors → Propellants → All stores → Vacuum Δv** to see what the attached vehicle can still burn. Select a motor for its individual flow and limiting supply.

| Burn order | Starting mass | Usable mixture | Trapped | Rated vacuum time | Ideal vacuum Δv |
| --- | ---: | ---: | ---: | ---: | ---: |
| 0 · Juniper 320 | 39,687.91 kg | 28,350 kg | 0 kg | 118.125 s | 4,510.42 m/s |
| 1 · Sundew 225 | 8,805.00 kg | 7,000 kg | 0 kg | 175 s | 7,131.42 m/s |

The display rounds the total after summing the unrounded stages, giving **11,642 m/s**. Each row assumes a full burn. At deck pressure the existing first-cutoff estimate is 8,512.43 m/s. Neither estimate predicts a specific orbit.

### Find a part or diagnose a shortfall

Both bays offer fuel, oxidizer and mount filters. Selecting a rating only changes the shelf. Search also accepts terms such as `LH2`, `CH₄`, `LOX` and `2.25m`. In **Inspect in 3D**, drag to orbit, right-drag to pan and scroll to zoom. **Fit** recentres the part. **Mount** and **Outlet** expose the opposite ends.

Open **Specs → Matching tanks** on a motor or steering thruster, or **Compatible motors** on a tank or spherical reservoir. These filters also work for older liquid boosters, service module reservoirs and jets with fuel in their fuselages. For example, a Flask feeds both a Kite engine and a Skiff booster. A solid booster burns only its own grain.

In **Flight estimates → Propellants**, check the tank number and the first depletion. A closed tank still adds mass. Select it, open **Adjust** and click **Part isolated** to reopen its outlet. A collar may isolate a full tank or jettison it before ignition. Keep a supply on the motor's side. A sealed pack with the right chemicals still has the wrong outlet. Add a separate tank. If Sundew's 225 oxygen tank starts at 50%, the pair can burn 3,500 kg, leaving 500 kg of hydrogen. Restoring 3,000 kg of oxygen balances this motor. Another motor on the same line can change the result.

### Reproduce a restart

In a measured ascent the collar separated at T+118.60 s and guidance established orbit at T+409.69 s. At T+500 s the orbit was 149.922 by 150.040 km. The attached stage held 802.23 kg of hydrogen and 4,813.41 kg of oxygen. At 180 kN in vacuum it could initially accelerate at 24.26 m/s² with an ideal 6,361.67 m/s remaining.

Pause at T+500 s. Open **Burns** and set the epoch to 560 seconds, tangential speed change to 40 m/s, outward to 0 and normal to 9 m/s. **Add burn**, set the rehearsal horizon to 100 s, then **Rehearse → Arm schedule → To next burn**. Advance 0.375 s and save while the instrument reads **Firing**. Advance to T+580.375 s. Restore the mid-burn save in a new process and repeat that interval.

An instantaneous 41 m/s velocity change would use 67.3032 kg. The rehearsed and measured finite burn used 70.6638 kg and delivered 304,529.961 N·s. The cost includes the actual throttle and spool history. The comparison checks the next tick, all 2,400 successive ticks in a pair of detached recorders and the final UI result including the single maneuver receipt. One recorder starts from the armed, pre-ignition flight. The other starts at the restored save. The reference measurements live only in the test profile.

## Art direction and provenance

The engines and tanks are original procedural meshes. [NASA Glenn's nozzle overview](https://www1.grc.nasa.gov/beginners-guide-to-aeronautics/nozzle-design/) informs the converging throat and smooth expansion. Sundew has a cooling loop, two pumps and a long carbon extension, informed by ESA's [expander demonstrator](https://www.esa.int/Enabling_Support/Space_Transportation/Expander_cycle_demonstrator) and [Vinci description](https://www.esa.int/articles/about-us/directorates/space-transportation/second-vinci-engine-ready-for-testing). Juniper uses a shorter jacketed bell and separate preburners. [ESA's methane demonstrator](https://www.esa.int/ESA_Multimedia/Images/2024/11/Prometheus_engine_for_Themis_flight_model_during_assembly) informed the machinery layout. The small steering units use valves, a catalyst bed and a heater, informed by [NASA's auxiliary propulsion study, figure 4-12](https://ntrs.nasa.gov/api/citations/19730011100/downloads/19730011100.pdf#page=29). No photographs, third-party models or game assets are bundled.

The workshop and exterior view use 4× multisampling. The turntable samples at twice the design dimensions or native window density, whichever is larger. It redraws on interaction. Tank markings use the engine's font outlines wrapped onto the mesh. The fine surface patterns taper off before they would alias at a distance. The optics and construction details are illustrative. No new cooling, pump, actuator or plume forces are simulated.

## Verification

The [Alder flight record](../assets/cryogenic/README.md) includes in-game captures, measured tank inventories and the restart comparison.

Run the following from the project root with Godot 4.7.2. The rendered checks need a display. The scenario is deterministic with no random seed. The three flight phases share only their disposable profile.

```sh
python3 tools/check.py --suite cryogenic --phase-timeout 0
python3 tools/check.py --rendered --suite paired_geometry --phase-timeout 0
python3 tools/check.py --rendered --suite propulsion_hardware --phase-timeout 0
python3 tools/check.py --rendered --suite cryogenic_day --phase-timeout 0
```

## Proposed interfaces and decisions

**Pending human review.** The additions are instruments and optional views. They add no restrictions on assembly, launch, feed combinations, time, controls or saves. The [human review record](../constraint-review.md) remains pending. In particular, a warning must never lock out rollout or silently change an outlet. Keeping the original unrestricted catalogue and the first-cutoff deck figures alone remains an alternative.

- **Readings.** `Review.inspect(design).vacuum` and `Craft.propellants().vacuum` return detached totals and ordered stages. Each stage reports its event index, whether it is already active, its starting mass in kg, rated firing time in seconds, usable mixture and trapped mass in kg and ideal Δv in m/s. The tank and motor IDs refer to the current assembly. `engines[id].shortages` records the affected feeds, causes and remedies. Looking again has no side effects. These fields are derived on request, never serialized.
- **Prediction.** Use the same part ratings, physical regions, released branches and proportional draw as flight. Project all enabled motors in the stage at full power in vacuum with zero gimbal and fixed attitude during each event. Sum force vectors before applying the rocket equation. Continue after a shortage with any motors that can still run, adding the resulting velocity vectors within that event. Sum the lengths across events, assuming a turn is possible between stages. The estimate excludes gravity, steering, air, startup transients, cooling loss and separation impulse. An air-breathing jet needs air.
- **Steering thrusters.** Plover's eight opposing jets share 283 kg in one reservoir. Firing them together consumes the propellant and shows 0 m/s of net Δv because their thrust cancels. Selecting individual valves still moves the tug. Guidance can select a subset or reserve these jets during a main engine burn, so use a maneuver rehearsal to estimate the cost of a specific command.
- **Attribution.** Count unused propellant once, when its tank leaves with the next release or remains at the end of the last event. An immediate release before the first burn is counted with that event. An unlit upper stage's future supply is not waste. A coast retains the budget of lit motors at zero throttle. Nonzero inventory alone does not establish that a motor can restart. The estimate describes a full burn of the selected vehicle. Guidance still needs a trajectory and a feasible acceleration. Switching early, sharing tanks or flying at partial power changes the outcome. The existing deck forecast still stops at the first depletion.
- **Presentation.** Retain one indexed model per part, its mount, bounding box, outlet and mesh-based picking. Both assembly bays and the exterior flight view use the same models. Smooth the silhouettes in their 3D viewports and offer a rotatable inspection view. This changes presentation cost without changing the solver, clock, maps or guidance. The visible gas at rocket outlets uses the measured nozzle pose, power and air density. A smooth optical profile runs along the camera ray using the existing flight clock. Colour, brightness and shock patterns are illustrative. Empty, cut, starved and detached outlets stay under the same actuator control. A reviewer can revert the geometry, exhaust and sampling independently of the catalogue and flight data.

On larger displays, draw the hardware at desktop pixel density. Keep picking, the pilot bezel and the flight camera fit in logical canvas coordinates so a resize cannot move the aiming reference. This costs more framebuffer memory and time on large windows. The alternative is to upscale the old fixed-size surface with softer edges. Both are presentation choices.

Rolling back these views or projections leaves every ship intact. Keep the stable IDs and original pack semantics even if a family is removed from browsing. A future alternative that opens sealed packs, adds boil-off or enforces ignition limits would change saved flights and would need a separate proposal, human decision and compatibility plan. None is active here.

# Launch site and saved identity

**Pending human review.** This is the first adapter from assembly to a celestial catalog. No additional site unlocks, vehicle classes, launch ratings or numerical gameplay limits are proposed. A vehicle can roll out in a vacuum even if its engine needs air. A catalog entry describes the available environment. Its presence does not guarantee a safe or successful flight.

## What changes at rollout

A blueprint records the hardware. A [workshop](../../core/flightline/workshop.gd) owns a bench, a library, a flight range and the choice of where to launch next. The [site resolver](../../core/astrodynamics/origins.gd) offers descriptions computed from the current Vela catalog. It supplies a fresh copy for each caller.

| Field | Meaning |
| --- | --- |
| `key.system_id` | Stable system identifier. The current catalog is `vela`. |
| `key.version` | Catalog edition, initially 1. This is separate from the checkpoint schema and game version. |
| `key.body_id` | Stable site body within that edition. Display names can repeat. |
| `label` | Name for the person choosing a site. Never used to identify a body. |
| `gravity_mps2` | Gravitational acceleration at the reference radius in m/s², computed as μ/r². Rotation and aerodynamic force are separate measurements. |
| `pressure_pa`, `density_kg_m3` | Static surface observations for the [engineering comparison](site-ui.md). |

The host gets options from `sites()`, sends a detached key to `select_site(key)` and presents `launch_site()` again. A declined request leaves the previous choice intact. Selection neither edits a blueprint nor transfers a craft. The [flight](../../core/flightline/flight.gd) resolves its environment at rollout and records the original key, launch epoch and hardware. Give the laboratory a different site while that flight continues and only the next rollout changes.

In this edition each body with a modeled surface has one reference pad. The rocket or runway pose starts on the reference meridian. Rollout rotates position, velocity and attitude to the shared epoch. A restored vehicle keeps its integrated pose. See [the common clock](site-time.md) for the distinction between solved and displayed time. The [restraint sensor](secured-wind.md) accounts for the reported aerodynamic load even while the craft is secured.

## Save and replay

The original Vela-only path retains the earlier save representation. The first choice of another origin switches the range to `flightline/6` and the workshop to `vela-workshop/6`. The selection then lives in `line.site` and every launch has an `origin`, including earlier launches and later returns to Vela. The range keeps these identities if the player changes back to the original site. The clock stays in seconds since the origin of the simulation. The launch epoch is `flight.epoch_s`. An active vehicle's age can differ from another's at the same instant.

[Restoration](../../core/flightline/records.gd) starts the gravity history at the declared launch body. Released stages inherit the parent's frame at separation. Later encounters update the affected piece. The resulting gravity frame has to agree with the physical checkpoint. Unknown identities, extra key fields, missing origins and incompatible schemas fail validation before the live session is replaced. A saved key cannot inject an environment or overwrite a registry. Legacy records without a key start at Vela. The independent docking exercise retains its original reference setup.

A change to the catalog has to account for old editions. Silently substituting the latest version can make an intact flight unreproducible. If an edition is unavailable, the player should retain the original file and current session. A future migration can be tested explicitly against saved flights. To return to the previous client, first use a compatible checkpoint from before the additional site was selected. Removing the fields would lose launch history.

## Exchange with the Worlds lead

The [planet milestone](../../tasks/worlds/m10-01.json) owns data, orientation, terrain, air, weather and light. The range owns the selection, configuration of the vehicle, transition history and save transaction. The current resolver exercises the contract against three existing locations. It does not import a Solar System or assign a real date to Vela. The current flight map still identifies its gravity environment by μ and radius. Distinct worlds can share both. Explicit identity through the active frame, forecast and transition code needs a separate integration test before using arbitrary systems.

For the next exchange, supply a system edition, an unambiguous date and time scale for simulation zero, the frame transform, a body identifier and an observation at a known position and instant. Compare the same observation after a late launch, time warp, a partial tick and restoration. Carry the initial epoch with each system. Test two distinct bodies with identical gravity and radius, a missing edition and an authored body with a duplicate display label. Surface height, local gravity and moving air then come from the world's sample at the actual site. Model the engine response in the propulsion domain. Graphics settings have no role in the exchange.

## Reproduction

- [Site identity](../../tests/flightline/sites.gd) checks copied data, physical rollout, released pieces, a later launch, legacy restoration and rejected edits.
- [Mixed flight record](../../tests/flightline/site_fleet.gd) saves an aircraft, a spacecraft under attitude control and two paired flights while the next site is elsewhere. It checks both generations of the on-disk checkpoint.
- [Player journey](../../tests/flightline/site_day.gd) takes the same rocket to three sites from the actual sandbox. Two guided ascents resume in new processes while the first vehicle remains secured.
- [Player instructions](../24-launch-sites.md) give the controls, intervals and measured outcomes.

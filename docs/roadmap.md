# Open Orbit release roadmap

[Play the current sandbox](../README.md#start-playing) · [Message board](https://github.com/NightTrek/open-space-program/issues/29) · [Current milestone](https://github.com/NightTrek/open-space-program/milestone/1) · [Pick a task](https://github.com/NightTrek/open-space-program/issues?q=is%3Aissue+is%3Aopen+label%3A%22starter+task%22)

## v1.0 · Build, fly, learn and try again

A society of robots runs an ocean launch facility. You can start with an empty bay, design a rocket or aircraft, fly it, see where the design fell short and change it. Start with all parts, sites and instruments available. An evening spent learning to dock is a complete session. No funding, campaign, science unlocks or online service stand between the player and the next launch.

The v1.0 target is **a single-player sandbox**. We use recognizable engineering operations, original controls, original characters and our own art. A robot has a purpose. A survey pilot can tell the player how far the craft has drifted and where home lies. It should be possible to check that reading against the aircraft and its instruments.

### Development order

The owner’s [spaceflight-first direction](https://github.com/NightTrek/open-space-program/issues/313) is to establish familiar KSP-style player journeys before differentiating the game, using our own art, names, controls and implementation.

1. **Spaceflight first:** build, launch, orbit, maneuver, visit a moon, return, rendezvous, dock and recover. Prioritize a complete, enjoyable loop with understandable failures and reliable saves.
2. **Aeronautics next:** build and fly planes and spaceplanes, navigate, land and retry. Shared flight and construction work can overlap with spaceflight.
3. **Land vehicles after that:** build and operate rovers on traversable terrain, navigate, deploy, recover and save. Surface work needed for a spaceflight journey can proceed earlier.

This is a priority ordering, not a feature ban or a hard release gate. Judge progress by playable journeys, not issue counts.

### How to judge progress

The middle column links to existing behavior. The final column is work to investigate. A closed issue in the middle column records completed evidence; open issues in the final column identify remaining work, not features already available. Use a named revision for every claim about what runs.

| Player journey | Evidence in the current game | Next evidence to seek |
| --- | --- | --- |
| Make a vehicle from scratch | [Vertical and aircraft bays](13-engineering.md), [reusable stages](28-assemblies.md), [first launch and restore](https://github.com/NightTrek/open-space-program/issues/47), [paired tanks](15-propulsion.md) | Observe a first build from an empty bay. Locate an unreachable control, unclear attachment, wrong stage or unexplained estimate; a stock-design walkthrough is not a novice build test. |
| Know what will happen at ignition | [Assembly forces](19-loads.md), [attitude authority](21-attitude.md), [staging ownership study](https://github.com/NightTrek/open-space-program/issues/42) | Keep engine demand, line depletion, moving mass and detached parts consistent under different frame rates and across a new design. |
| Fly a mission | [Manual Spire orbital revolution](https://github.com/NightTrek/open-space-program/issues/78), [assisted Courier moon round trip](playtests/courier-journey/README.md), [map/transfer inspection](playtests/current-flight-views/README.md), [crowded chart study](https://github.com/NightTrek/open-space-program/issues/37) | Read the frame, active craft, control owner and next physical event while switching between map and flight. Identify stale predictions and make [forecast inspection](https://github.com/NightTrek/open-space-program/issues/226) usable by keyboard and controller. |
| Bring a craft back | [Guided Practice lock and release](playtests/docking-journey/README.md), [two-launch rendezvous and missed alignment](playtests/two-launch-rendezvous/README.md), [resume and switch trace](https://github.com/NightTrek/open-space-program/issues/36), [Courier atmospheric recovery](playtests/courier-journey/README.md) | Complete an ordinary two-launch [final alignment and dock](https://github.com/NightTrek/open-space-program/issues/409), recover from failed attempts and prove what remains recoverable at each [storage step](https://github.com/NightTrek/open-space-program/issues/44). |
| Rely on a robot flight crew | [Current controls](../README.md#start-playing), [Oriel’s bearing instrument](https://github.com/NightTrek/open-space-program/issues/51) and [visual direction](08-engine.md) | Make control ownership and unavailable readings clear. The observed bearing is not a claim that the robot can direct every flight; [robot-pilot flight work](https://github.com/NightTrek/open-space-program/issues/55) is separate. |
| Recognize hardware and worlds | [Vehicle models](../client/studios/), [launch conditions](24-launch-sites.md), [finish study](https://github.com/NightTrek/open-space-program/issues/49) | Check [service access](https://github.com/NightTrek/open-space-program/issues/48) and the [Sun–Earth–Moon authoring project](https://github.com/NightTrek/open-space-program/issues/50). Preserve Vela and distinguish authored estimates from sourced measurements. |

These linked playtests record their tested revisions and assistance. The successful manual orbit was a known-recipe flight, not a novice test; the Courier round trip used guidance. Practice docking locked and released a prepared pair, while the independent launches paid for the approach but did not lock. The [30 December replay](playtests/current-flight-views/README.md) restores a 48 m rendezvous, not a successful final dock. Terrain contact is still a smooth sphere and heating/load estimates are not automatic craft destruction ([engineering guide](13-engineering.md)). These are gaps to investigate, not grounds for new arbitrary restrictions.

### Design for a pilot at the controls

- Keep the selected craft and bay obvious. Editing the next design should leave a previous flight intact. Show units at the point of entry and preview the consequence of a stage, separation or control change.
- Keep routine operations close. Give keyboard and pointer users a clear route between the assembly bay, flight, map, pause, recovery and return to design. Check focus after dismissing a panel and avoid an unintended command during text entry.
- Use real engineering references for proportions, clearances, fasteners, nozzles, gimbals, wiring, heat protection and surfaces. Make the model readable at assembly, flight and thumbnail scale. Record source, rights, scale and any artistic approximation.
- Derive instrument readings from the same authoritative state used by flight. Label an estimate, a measured result and missing data differently. Show the frame and clock. A change of rendering quality should leave flight and saves reproducible.

### Engineering work that supports every journey

Use the [domain map](12-domains.md) to locate the state owner. Give another contributor a narrow input, observable result and regression case before splitting a change across domains. Review numerical error, command ordering and checkpoint compatibility alongside frame cost. Record the machine, workload and comparable samples for [performance claims](08-engine.md). Synthetic workloads describe those trials only.

The [verification catalogue](../verification/README.md) connects properties, assumptions, proofs, counterexamples and end-to-end checks. A small experiment can expose a bug early. Before merging, preserve the [full release verification](10-verification.md) on the integrated revision. Propose new constraints in the [human decision record](constraint-review.md). This roadmap creates no automatic restrictions or release dates.

## Later releases

| Release | Product direction | Question to preserve while building v1.0 |
| --- | --- | --- |
| v1.1 | Server multiplayer for up to 32 simultaneous players | Can separate clients agree on time, control authority, staging, docking and recovery when a pilot reconnects? |
| v1.2 · Science | First experiments, instruments and observations | Can a measurement name its instrument, body, location, time and conditions? |
| v1.2 · Campaign | Money and a campaign alongside sandbox | Can costs and progression live outside flight and leave existing sandbox craft usable? |
| v1.3 | More science to collect and practical uses for results | Can an observation improve a later decision, for example estimating an atmospheric approach? |
| v1.4 | Structured creation and review of AI-authored assets | Can a contributor supply a versioned description, source and rights, geometry, material, attachment, physics and tests for independent inspection? |

The two v1.2 efforts share the requested release number. The 32-player figure is a future engineering target. No current network capacity is claimed. The early [program and logistics experiments](legacy-program.md) remain available for study while work concentrates on the sandbox. Trade between planetary settlements is a longer-term idea without a version commitment.

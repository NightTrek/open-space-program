# Open Orbit release roadmap

[Play the current sandbox](../README.md#start-playing) · [Message board](https://github.com/NightTrek/open-space-program/issues/29) · [Current milestone](https://github.com/NightTrek/open-space-program/milestone/1) · [Pick a task](https://github.com/NightTrek/open-space-program/issues?q=is%3Aissue+is%3Aopen+label%3A%22starter+task%22)

## v1.0 · Build, fly, learn and try again

A society of robots runs an ocean launch facility. You can start with an empty bay, design a rocket or aircraft, fly it, see where the design fell short and change it. Start with all parts, sites and instruments available. An evening spent learning to dock is a complete session. No funding, campaign, science unlocks or online service stand between the player and the next launch.

The v1.0 target is **a single-player sandbox**. We use recognizable engineering operations, original controls, original characters and our own art. A robot has a purpose. A survey pilot can tell the player how far the craft has drifted and where home lies. It should be possible to check that reading against the aircraft and its instruments.

### How to judge progress

The middle column links to existing behavior. The final column is work to investigate. A link to an issue indicates a proposal, not a feature already available. Use a named revision for every claim about what runs.

| Player journey | Evidence in the current game | Next evidence to seek |
| --- | --- | --- |
| Make a vehicle from scratch | [Vertical and aircraft bays](13-engineering.md), [reusable stages](28-assemblies.md), [paired tanks](15-propulsion.md), [cryogenic flight](proposals/cryogenic-stages.md) | Observe a first build from an empty bay. Locate an unreachable control, unclear attachment, wrong stage or unexplained estimate. [First launch](https://github.com/NightTrek/open-space-program/issues/47) |
| Know what will happen at ignition | [Assembly forces](19-loads.md) and [attitude authority](21-attitude.md) | Keep engine demand, line depletion, moving mass and detached parts consistent under different frame rates. Show a [counterexample for lost parts](https://github.com/NightTrek/open-space-program/issues/42). |
| Fly a mission | [Launch site](26-geographic-launches.md), [burns](14-maneuvers.md), [atlas](16-atlas.md), [passes](27-passes.md), [transfers](25-interplanetary.md) | Read the frame, active craft, control owner and next physical event while switching between map and flight. Identify stale predictions. Check [a crowded chart](https://github.com/NightTrek/open-space-program/issues/37). |
| Bring a craft back | [Landing](18-landing.md), [docking](17-docking.md), [return with a surface stop](20-return.md) and [a powered circuit](23-aircraft.md) | Recover from a missed approach, an interrupted save or a failed first design. Locate [a resume divergence](https://github.com/NightTrek/open-space-program/issues/36) and prove what remains recoverable at each [storage step](https://github.com/NightTrek/open-space-program/issues/44). |
| Rely on a robot flight crew | [Current controls](../README.md#start-playing) and [visual direction](08-engine.md) | Build [Oriel’s bearing instrument](https://github.com/NightTrek/open-space-program/issues/51). Give the robot a real observation, a recognizable moving mechanism and an explicit indication when no reading exists. |
| Recognize hardware and worlds | [Vehicle models](../client/studios/) and [launch conditions](24-launch-sites.md) | Check [service access](https://github.com/NightTrek/open-space-program/issues/48), [finishes](https://github.com/NightTrek/open-space-program/issues/49) and the [Sun–Earth–Moon authoring project](https://github.com/NightTrek/open-space-program/issues/50). Preserve Vela and distinguish authored estimates from sourced measurements. |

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

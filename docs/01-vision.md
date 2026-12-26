# 01 · The game and its first playable mission

**Current release direction** · [v1.0 is a single-player sandbox](roadmap.md). A cooperative of robots builds and flies original spacecraft and aircraft. Its pilots help the player understand real instruments, control authority, motion and risk. Everyone begins with the full catalogue. The logistics and freight journeys below describe longer-term design studies and the original prototype. They do not gate sandbox play.

**A flight matters twice.** The player has to get a vessel there. Then the people at the destination have to be able to depend on it. Start with a single pilot correcting an approach. End with a network of settlements that can survive a missed shipment.

Open Orbit is a working repository name. This is an original single-player engineering and logistics game. Desktop comes first. The player runs a cooperative of shipwrights and pilots around Vela, a stormy ocean world where communities live on drifting dry docks. Orbiting observatories predict when the docks must move. A late filter shipment gradually reduces forecast coverage, making the next landing harder to plan.

## Design promises

- **Explain the failure.** Every loss should leave a useful record. Show the first broken constraint, its time and location, then the consequences. Let the player pause, inspect a graph, fork a rehearsal and try a different design.
- **Physical continuity.** Fuel, freight, crew and structures have locations. Changing focus, speeding up time or reloading cannot create a second copy. A depot built in one expedition can rescue another.
- **Earn automation.** The player can fly manually and delegate well-understood trips. A scheduled voyage uses an actual vessel and stock. It stops for decisions outside its proven limits.
- **Scale without compulsory paperwork.** A player can complete exploration objectives without managing prices. The freight campaign adds demand, risk and long-term investment to the same physics.

## Earlier prototype sequence

**M0 · First Freight, included prototype.** Start in orbit with a preconfigured tug. Load 200 kg of filters at Cairn, commit an ideal departure, coast, match, dock and settle at Loom. Save after departure, close the process, restore and finish. The map is schematic. The encounter is pre-aligned and the docking step records permission to exchange cargo. There is no flight stick control or contact solver in M0.

**M1 · Fly the last kilometre.** Replace the final scripted approach with controllable relative flight. Start 1,000 m behind a cooperative target. Inspect closing speed, translate, brake, align, request clearance and capture. A pilot who overshoots can recover without restarting. Require replay, keyboard and controller completion, an invalid approach and a save just before capture.

**M2 · From water to orbit.** Design a launch vehicle around the tug, fly from a floating deck, separate stages, insert into a safe orbit, rendezvous and recover a reusable section. Require a second usable design with different staging and a traceable failure under bad loading. This is the first broad engineering demo.

**M3 · Beyond the home port.** Survey a moon, land, deploy a surface instrument, return a sample and establish a refuelling stop. Handle darkness, relay outages, a stranded crew and a rescue. Support free construction, research expeditions and a funded campaign. Only call the flight foundation complete after repeated saves, long coasts and multi-vessel encounters pass.

**M4 · A working route.** Dispatch a previously flown ship to a second planet with autonomous ports, finite production and two buyers. Handle delay, partial delivery, a missed window and a reroute. The strategic layer expands only after M3. M0 establishes custody and time semantics without introducing a full market.

## Player journeys

### First twenty minutes of the engineering demo

1. Receive a manifest and choose a tested carrier or a blank deck. The sample vehicle can fly as issued. Highlight the cargo mass and the return reserve.
2. In rehearsal, shift the container sideways. Show the thrust offset and predict which way the vehicle will pitch. Move it back using a snap point, then compare the old and new predictions.
3. Launch with a guided attitude corridor. The player can disengage at any time. Cut thrust when the projected high point clears the air and coast to a planned insertion.
4. Save in orbit and inspect how a longer coast affects arrival phase. Switch to the target, return to the tug and verify that both clocks agree.
5. Match, dock and unload. The receipt gives the actual mass delivered, expenditure, time and the next forecast service restored. Offer the flight trace as a starting point for a repeat trip.

### A later choice with consequences

A storm closes one deck. Launch light from a second deck now, wait to launch a large combined load, or divert an existing ship and pay a cancellation cost. Preview fuel margin, time without forecasts, cargo displaced and money at risk. Preserve the alternatives in the mission log so the player can understand the eventual result.

## Boundaries and decisions

Use original world data, names, silhouettes, interface, sounds, writing and balancing. Source or author all material with documented rights. Avoid requiring another game's installation. Online multiplayer, real monetary transactions, a seamless galaxy, combat and full fluid simulation are outside the first release. A real-time network architecture would change time acceleration and is a separate design decision.

The milestones are acceptance boundaries, not release dates. A requirement below describes intended behavior unless explicitly identified as running in M0. Numeric targets are proposed engineering tests. The experience takes priority over adding destinations or part counts.

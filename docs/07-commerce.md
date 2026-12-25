# 07 · From cargo custody to planetary economies

**Start with a filter, not a market.** A sealed pallet has mass, a custodian and a destination. It changes the burn. It arrives only if the ship does. Every later route, warehouse and price depends on those facts.

## LOG-01 · The minimum durable record

M0 represents one fixed shipment with integer kilograms and credits. Before adding multiple payloads, migrate to stable IDs and integer grams and minor currency units. Convert to floating-point kilograms only at the physics boundary. Give each world branch its own ledger. Include a unit version in the save. Never interpret old kilograms as grams.

A lot records commodity, quality, quantity, owner, physical container, custodian, reservation, origin and parent lots. A container has mass and volume limits, handling type, power requirement and access path. A reservation reduces available stock without relocating anything. Splits consume the parent and issue children with matching totals. Merging requires compatible ownership, condition and proof rules. A transfer changes custody and vessel mass together.

The authoritative command carries a unique ID, expected inventory revision, source and destination, lot, quantity, agreement and epoch. Check authority, co-location or locked conduit, stock, capacity, compatibility and price terms. Commit debits, credits and a receipt together. A retried identical command returns its receipt. A reused ID with different arguments fails. Competing commands are ordered by tick and stable ID. A stale revision must reread the stock.

## LOG-02 · Why a route needs a ship

Plan a service with endpoints, vessel class, proven flight, minimum load, turnaround, crew requirement, fuel reserve, permitted transfer windows, maximum forecast error and cancellation policy. Forecast all legs including return or recovery, cargo handling, berth occupancy, fuel bought en route and maintenance. Show uncertain arrival as a range.

Require a successful proving flight before offering delegated service. Store its trajectory constraints, vehicle revision, payload interval, demonstrated landing limits and observed consumption. Recompute the next departure and phase from the current ephemeris. Replaying a list of thrust inputs on a different date is invalid. If a replacement engine changes performance outside the envelope, require fresh qualification.

A voyage moves through proposed, reserved, loading, outbound, holding, unloading, turnaround and closed. Offer manual takeover at any point through the same authoritative vessel state. When a destination closes, choose a holding orbit, an alternate with enough stock and capacity, or a return while reserve permits. If none are safe, pause and offer rescue. The cargo remains aboard until physically transferred or explicitly lost.

## LOG-03 · Production, people and prices

A settlement begins as a collection of ports, storage, power systems, workshops and inhabitants. Each production recipe has inputs, time, staffing, power, outputs, waste and minimum batch size. Reserve inputs and output capacity before starting. On power loss, pause progress at the depletion epoch. A refinery processing 100 kg of feed into 65 kg of usable stock and 35 kg of waste cannot run against a full waste tank.

Track residents in cohorts by location and occupation. Staff, living space, supply days and service reliability constrain growth. Migration requires actual passenger seats and a destination berth. Keep named flight crew separate from cohort totals. A shortage first consumes reserves, then suspends nonessential activity, then drives emergency orders. Expose which constraint stopped production. Give players time to act.

Use capped buy orders and minimum sell prices. Match the highest bid to the lowest compatible ask at the same port, then oldest timestamp and stable ID. Trade at the older order's limit price. Lock buyer funds at placement and seller inventory on offer. Release unused balances on settlement, expiry or cancellation. A price at another planet is information with an age, never instantaneous stock. Cross-planet fulfilment requires a voyage and a stated allocation of transit risk.

## LOG-04 · Worked delayed shipment

Loom needs 200 kg at 3 credits/kg. It escrows 600. Cairn holds 260 kg and reserves 200, leaving 60 freely available. A second request for 80 fails unless partial fulfilment is enabled. Loading puts 200 aboard the tug and leaves 60 on the shelf. Ownership stays with the sender until inspection.

At arrival the berth accepts only 150 kg. Under partial terms transfer 150, pay 450 and keep 50 aboard with 150 in escrow. At expiry release the 150 back to the buyer and unreserve the rejected lot. End with **60 + 50 + 150 = 260 kg** and **450 + 150 = 600 credits**. Under all-or-nothing terms move and pay nothing until the berth can take all 200. Neither variant is the single successful M0 fixture.

Run the same sequence with a duplicate arrival message, a checkpoint after the first payment, a lost ship and a diversion. A destruction event moves unrecoverable mass into an explicit loss record. A salvage event can recover only tracked debris. Do not both pay insurance and deliver the same lost lot without a documented adjustment.

## LOG-05 · Scaling test before expansion

Simulate three ports, two competing haulers and one constrained refinery over 30 days. Run with the player watching the ship, watching a surface base and jumping between alarms. Require equal event order, stock, population, payments and expiry results. Then stress 100 ports and 10,000 sleeping craft with a burst of simultaneous arrivals. Record peak queue size and wall time. Expand the population model only after conservation and time acceleration pass.

The first civilization milestone is a choice. A player can pay for redundant storage, operate two staggered routes or risk a cheap single carrier. Compare downtime, stranded capital and actual service continuity after one missed window. If one strategy wins under every demand pattern, change transport costs or failure exposure before adding more commodities.

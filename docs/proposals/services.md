# A shift across the fleet

**Pending human review.** These examples describe the current integration for M4-10. No new limit on fleet size, staffing, deliveries or duration has been approved. The [crew](crew.md), [research](research.md) and [timetable](service.md) records describe the tunable examples.

## Ship, landing party and freight

An uncrewed launcher can fly the same missions. Assigning a person changes inertia. A ticket reserves a place while the traveler and carried tools remain at the origin. On completion the origin loses exactly the mass the destination gains. The Petrel records this in its occupied dry mass. The cargo manifest continues to describe goods. An exterior operator on a tether retains a separate location and contributes to the moving system once.

The current landing party travels in the detachable craft. The carrier keeps its remote package and any pallets the pilot leaves upstairs. A landed person can walk out at the receiving base even when the pallet remains in orbit. Only the landed pallet is available for sale. A pilot using the surface controls can leave the lander with tools. The mass carried outside leaves the vehicle until boarding. A remote operator uses the earlier expedition equipment.

For the example carrier, an extra 91 kg changes the thrust required for the loaded 300 s descent beyond the example engine's 4.5 kN. The editable duration changes the burn. The same party can land on a 330 s profile. These are comparison flights. The player can change the payload or the duration.

## Electrical supply and dispatch

While connected to a port, **Shore power** transfers up to the smaller of available workshop energy and empty battery space in whole joules. The exchange replays an identified receipt and the radio record tracks cumulative incoming energy. A missing port, full battery or exhausted supply cannot create a transfer. The workshop and the battery change together. Starting from a depleted 36 kJ example battery and 360 kJ at Cairn leaves 324 kJ at the workshop. Vessel loads then draw on the battery as usual.

An optional delegate drives a Petrel through the flight model. The same fleet clock advances schedules, pilots, radio links, trade and trajectories. The progress control permits a pause between integration steps. A held payment belongs to the order until physical delivery or release. A flight scheduled on paper cannot complete an interplanetary cargo movement on its own. The player flies the transfer and delivers at the actual port. An empty schedule has no standing instructions.

## Checkpoint lineage

The v5 host writes an exact numeric JSON envelope for binary64 and signed integers. A marker distinguishes this encoding from the earlier plain JSON. Numeric-looking strings are escaped. No object loading is involved. Load reconstructs crew, mass, schedule, market, radio, site, publications and physical vehicles before replacing any live program. Keep a copy to reopen an old program in a previous build.

[The v4 fixture](../../tests/fixtures/vela-fleet-4.json) came from Godot 4.7.2 running revision `fd73373`. A default rocket and a survey aircraft launched together after a 500 kg contract to Shoal at three credits per kg. At 48.5 s the previous production writer saved an ascent, an airborne Petrel and 1,500 credits in escrow. The new reader has to complete that flight and guard against a duplicate payment.

Use `python3 tools/check.py --suite inheritance` for the older file and `python3 tools/check.py --suite agency_ui --rendered` for the five-process shift. Each step uses the running game's buttons and fields. A separate integrated test exercises the loaded lander and another keeps the freight aloft. This evidence does not establish hardware performance, human approval or resistance to deliberate rewriting of the entire save history.

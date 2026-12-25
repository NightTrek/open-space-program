# People aboard the cooperative fleet

**Pending human review.** M4-07 proposes optional named crew. All current flights can remain remotely operated. A qualification, a low supply indication, an unassigned pilot or a crew member asking for rescue does not lock a flight or a destination. New endurance or training consequences require human review through the [constraint record](../constraint-review.md).

## Proposed custody and operating model

A person has one body, one suit and one physical location. Each portable item is either held by one person or stored in one place. A destination seat is identified by its host and occupant. Reserving it keeps the person and their gear at the source. Closing a hatch, losing pressure or breaking the physical connection cancels the reservation before any movement. This models physical contact and custody. No fixed seat count, personnel quota or time limit applies.

A docked pair uses the host's confirmed joint. Ships on a common deck, at a station or at a receiving port share the corresponding connection. A selected ship or a similar name does not imply contact. Boarding, rescue and gear transfers reconcile mass at the instant custody changes. The host can decide how to model a physical walkway, without letting a changed fleet order transport a person.

The first independent EVA represents a tethered operator at a moving hatch. The operator inherits the hatch point velocity. The tether keeps them at that handhold while time advances. A rescue ship can take custody through its own open hatch when physically connected. There is no free-floating propulsion, decompression injury or automatic death rule. A separate Skein field walk and rover ride follow the host's surface coordinates, collected material and field clock. The named pilot and suit can replace the existing illustrative 100 kg remote field package. The host retains independent ownership of the geological samples.

A selectable suit monitor estimates oxygen, battery and carbon-dioxide scrubbing reserves. Its figures are authored examples, with no automatic injury, expenditure or qualification gate. A human reviewer could retain the advisory model, substitute independently sourced suit data or disable supply tracking. Reversing the feature should retain the location, carried equipment and activity history in all cases.

**Human reviewer and decision remain pending.**

## Interface and evidence

Build the detached contact description with `Context.build(world)`. Supply stable `crew_ship_tag(i)` and `crew_air_tag(i)` if arrays can be reordered. In an append-only fleet the defaults are `flight-1` and `air-1`. Connect the panel’s `command` signal to a host transaction that calls `roster.command(action, person, target, context, item)`, checks its Boolean return and reconciles the mass deltas on every affected vehicle. Expose `roster.reason` via `panel.set_notice` and refresh with `panel.present(roster, context, target)`.

| Measurement | Scope |
| --- | --- |
| `mass_kg(tag)` | People in the compartment, worn suits, held equipment and stowed equipment |
| `mass_kg("eva/" + id)` | Tethered person, worn suit and held equipment |
| `mass_kg("field/" + tag)` | Named field operator, worn suit and held equipment |
| `manifest_kg(tag)` | Compartment plus the expedition’s named field operator |
| `pilot_mass_kg(tag)` | Pilot and suit alone, zero for remote flight |

Each quantity is a view of one ledger. Use the compartment delta for a crewed vehicle and the manifest delta for an expedition that already owns its field party. Count the illustrative remote package only when it is actually installed. The host owns the swap and any physical reconciliation. On an aircraft the illustrative door is 0.5 m aft, 0.9 m to the side and 0.65 m above the reference point. Its velocity includes rotation about the body origin. Orbital vehicles use the point-mass approximation.

Call `sync(context)` when the world advances and at support, hatch, field and attachment changes. Activity time is measured between host observations. If an entire aircraft crossing falls between two grounded observations, the roster can record the sortie from the takeoff latch and destination change. It cannot infer the airborne duration from a clock that includes time tied to the deck. To measure that duration the host should synchronize at liftoff and touchdown. Monitoring consumes the illustrative stores only during exterior operations. Refill exchanges the cartridge and battery for equal-mass replacements.

`snapshot()` detaches the ledger. `restore(data, context)` checks the version, profiles, counters, linked locations, tether pose, ownership, log order and pending tickets before replacing a live roster. Older host worlds can initialize an uncrewed roster and synchronize it to their current epoch. The cooperative’s six people and four portable items are authored examples, with no numerical ceiling on installed seats.

Run `godot --headless -s tests/crew.gd` for transfer, rescue, actual launch, host adapter, field activity and malformed archive checks. Run `godot --headless -s tests/crew_ui.gd` for viewport input and reservation restart. The same script on a rendered display checks four image captures in `reports/`. Portraits are original procedural drawings.

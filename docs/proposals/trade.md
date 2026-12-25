# Cargo custody and local exchange

**Decision pending human review.** This is an optional sandbox for the shipment in [LOG-04](../07-commerce.md). No stock check, contract, price, elapsed time or trade outcome is a prerequisite for launching a craft. The examples below are editable starting conditions. They establish neither a campaign economy nor a constraint on vessel designs.

## Fly one delivery

An existing ship can enter the ledger with a tagged pod. The yard has already included its cargo in the launch mass. Bind the ship exactly once using its persistent identity, independent of the current selection. The flight adapter reports departures and arrivals. The ledger cannot certify the trajectory itself.

```gdscript
const Exchange = preload("res://core/trade/exchange.gd")
var exchange := Exchange.new()

func demonstration() -> void:
    exchange.bind("tug-7", "filters", "cairn")
    exchange.accept("shipment-1", "tug-7", "loom", 3)
    exchange.locate("departure-1", "tug-7", "")
    exchange.advance_to(2200)
    exchange.locate("berth-1", "tug-7", "loom")
    var receipt := exchange.deliver("unload-1", "shipment-1")
    if receipt.ok:
        print(receipt.grams, " g delivered for ", receipt.paid_mcr, " milli-credits")
```

The sample pays 600,000 milli-credits for 200,000 grams. There are 1,000 milli-credits per credit. A price of 3 milli-credits per gram is exactly 3 credits per kilogram. Never add the pod's initial load a second time. At the physics boundary use pod hardware mass plus `cargo_g(tag) / 1000.0` for current total payload in kilograms. Apply a transfer to the live ship and ledger together, preserving the original blueprint and the ship's dry pod mass.

The initial four locations are Cairn on Vela's sea decks, Loom in orbit, Skein base and Orra. A port identifier signifies physical custody at that location. An empty location means the pod is in transit. Each lot has exactly one container, represented by either a port or a pod tag. The owner remains the sender until inspection. A split retires its parent and creates two children with matching combined mass. A rejected or cancelled shipment remains physically where it was. A recorded loss removes the lot and increases explicit lost mass.

## Data and operations

Use the exchange methods for mutation and read the `state` dictionary as a view. For an inspector, `recipes()` returns a copy of the active setup's recipe book. `request(id)` returns a copy of `[kind, args, expected_revision]` or an empty array for an unknown request. Use the change in `port_mass_g(port)` for a station's warehouse mass change across transfers. This sum includes all owners, held cargo and production inputs physically present. It excludes payloads aboard vessels and any future workshop output. `configure(Exchange.defaults())` starts a **new** ledger. To adjust initial assumptions, edit a fresh defaults dictionary before configuring it. Existing saves preserve their own starting conditions. All transaction calls report `ok` and `reason`. Successful receipts are stored by ID. An identical retry returns the saved receipt without another transfer. Reusing an ID with different arguments fails. A failed operation does not reserve the ID.

| Operation | Behavior |
| --- | --- |
| `bind(tag, cargo_id, port, capacity_g)` | Commission a new external load from a yard design and count its mass as introduced. Defaults are Cairn and unspecified capacity. The receipt ID is `bind/` followed by the tag. |
| `accept(id, tag, destination, price_mcr_g, deadline_s, partial, grams)` | Reserve cargo already on board and hold buyer funds. Omitted terms default to 3, no deadline, partial allowed and all unreserved cargo. The command ID becomes the contract ID. |
| `reserve(id, origin, destination, cargo_id, grams, price_mcr_g, deadline_s, partial)` | Reserve carrier-owned warehouse stock for future loading. Held stock is physically present and unavailable to another buyer. |
| `load_contract(id, contract_id, tag)` | Place that reservation aboard a co-located pod with matching contents and sufficient space. |
| `locate(id, tag, port)` | Record a verified fleet location change. A destination order never initiates travel. |
| `deliver(id, contract_id, grams)` | Settle at the destination using the agreed unit price. Omitted grams means all remaining. Partial terms permit a smaller handover if space runs out. |
| `refill(id, tag, cargo_id, grams)` and `unload(id, tag, grams)` | Move free carrier stock at the current port. An omitted unload quantity returns all free cargo. |
| `cancel(id, reference)` and `lose(id, tag)` | Cancel a contract, market order or job, or record the physical loss of a vessel. Release outstanding reservations and escrow. No extra penalty is applied. |
| `order(id, side, port, account, cargo_id, grams, price_mcr_g, deadline_s)` | Place a buy or sell order against local physical stock. Omitted deadline means no expiry. |
| `produce(id, port, recipe, batches)` and `charge(id, port, joules)` | Request one or more finite batches, or record an external power contribution. |
| `advance_to(epoch_s)` | Move to an absolute, nondecreasing integer second. Jump directly between scheduled events and active production boundaries. |
| `snapshot()` and `restore(data)` | Save a branch's initial conditions, successful commands and clock. Replay into a new candidate before replacing active state. |

`free_cargo_g(tag)` excludes commitments. `available_g(port, cargo_id)` counts unreserved stock across owners. Pass a third argument of `"carrier"` for stock that the carrier can load. `room_g` accounts for future workshop output. `totals()` compares mass in containers plus losses with introduced mass, and cash plus escrow with initial funds.

`submit(id, kind, args, expected_revision)` provides optional optimistic concurrency. Compare against `state.revision`. The convenience wrappers omit the comparison. `submit_batch` accepts a dictionary keyed by command ID. Each value carries `kind`, positional `args` and optional `expected_revision`. Competing commands at the same epoch execute independently in stable ID order. A caller that sends sequential commands has already defined their order. Use distinct command IDs for distinct trips. Keep exchange snapshots scoped to one world branch.

The save schema is `exchange-g-mcr-s/1`. Its decimal strings prefix integers with `@` and double a leading `@` in user strings. This avoids converting 64-bit ledger integers through floating point when Godot parses JSON. Restore checks types, recipes, ordering, receipt uniqueness and executable accounting before committing. Replay checks consistency. It cannot establish that an otherwise valid alternative history came from a particular player.

## What determines the outcome

- **Supply.** A yard commission introduces the load selected by the player. The example catalog has 200 kg of filters, a 500 kg survey array, a 1,400 kg relay kit or an empty pod. Existing vessels refill from free local stock. An optional pod capacity or per-commodity storage capacity represents declared physical room. With no declared capacity the ledger applies no gameplay ceiling. The current pod tracks one commodity at a time. Multiple reservations may share the same load.
- **Orders.** Match only at the trading port. Better prices have priority, then earlier placement time and stable ID. A crossing order settles at the older order's price. Return surplus bid escrow immediately. The buyer's title changes locally, regardless of which world owns its account. A shipment deadline is inclusive through its stated second. After expiry the buyer recovers unused escrow and undelivered cargo is released in place.
- **Workshops.** The example uses one queue per port. Each job reserves inputs and output room before work begins. The filter recipe takes 100 kg of feed and yields 65 kg of filters and 35 kg of waste after 600 seconds at 100 W. Survey and relay batches convert 250 and 500 kg of feed into 200 and 400 kg of products respectively, with the balance as waste. The sample power costs are 150 kJ and 270 kJ. Configured recipes must conserve mass. With insufficient energy, progress pauses after consuming the available joules. Recharging resumes the remaining work. Cancelling leaves completed batches in stock, releases unprocessed feed and future room, and preserves energy already expended.
- **Time and precision.** The ledger uses integer seconds, gram quantities and integer joules. Supply the floor of the common clock at the transaction boundary. A partially powered final second completes on the next whole second. Very long quiet periods need no per-second iteration. Work still scales with actual batches, order events and the length of the saved command history. Integer overflow is rejected to avoid wrapping a payment or quantity.

## Evidence and choices for review

Run `godot --headless -s tests/trade.gd`. The worked scenario reserves 200 kg from 260, unloads 150 at the berth and leaves 50 aboard. At expiry the buyer receives 150 credits back and the carrier retains 450. Tests repeat it with all-or-nothing terms, a duplicate arrival, a restored receipt, loss and diversion. Additional cases check 100 ports, 10,000 quiet pods, long clock jumps, competing orders, power loss, replay above the exact JSON number range and a seeded mixed journey.

Open choices include multiple compartments, partial power intervals finer than a second, more than one workshop per port, and how to display commercial terms. A separate physically tracked supply campaign could source initial pod loads from production. That would change the launch experience and remains inactive. The alternative is to retain free sandbox commissioning and make finite local replenishment entirely optional. Compare how often the two modes strand a new player, then record any human decision in [the review record](../constraint-review.md). Existing scenarios can keep their original terms or use a new editable setup without changing saved histories.

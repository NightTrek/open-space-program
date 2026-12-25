# Exchange desk

**Pending human review.** This optional interface exercises the [cargo ledger](trade.md) with the active fleet. It introduces no unlock, fee, route requirement or constraint on launching a vessel. The illustrated route identifies the endpoints of a proposed booking. It does not predict flight time or steer a ship.

## Try a shipment

1. Select a vessel carrying filters. Its pod and the local warehouse have separate inventories.
2. Open **Shipments**. The demonstration fields start at 200 kg, 3 credits per kg and no deadline. The default destination is Loom. **Accept aboard** holds stock on that vessel and moves 600 credits from the buyer to escrow. **Reserve stock** instead books carrier inventory at the selected warehouse. Use **Load reservation** when the vessel is there.
3. Travel in Flight. The fleet reports physical custody when the ship reaches the buyer. Changing the warehouse, buyer or market account cannot move cargo between worlds.
4. Choose the shipment in the right column. **Deliver** with a blank quantity hands over the remaining amount. If the contract permits partial delivery, enter 150 kg to receive 450 credits and leave 50 kg aboard. A cancellation refunds unspent escrow and releases the remaining cargo in place.
5. Check **History** for the receipt. Commands and automatic events appear in descending ledger order, including events that share the same second. The amounts on historical receipts describe the original handover.

A warehouse transfer uses the editable shipment quantity. **Refill** takes the selected commodity from carrier inventory. **Unload** returns free pod cargo to its actual berth. Operations that lack a physical pod, port or active reservation show an unavailable control or a ledger error. Account selection is a sandbox tool for trying competing orders. A market match transfers legal ownership at the chosen warehouse. The workshop uses its port's configured recipes. **Add external power** records a contribution from outside the simulated supply chain. The program clock advances in flight.

## Integration and checks

Mount `client/trade/exchange.gd` under the program navigation and call `present(world)` when the screen opens or the shared state changes. The view reads the active exchange, ship selection, design and pod tag. It submits economic actions through `world.trade(kind, args)` with ledger argument order. The fleet supplies request IDs, updates physical mass and controls `bind`, `locate` and `lose`. The view emits `navigate(page)` for Program, Shipyard, Flight and Map, and `message(text)` for confirmations and errors.

Run `godot --headless -s tests/trade_ui.gd` with the program palette installed. The fixture delegates every economic operation to the real exchange. Tests inject pointer and keyboard events, exercise all tabs, check exact gram conversions and verify that restoring a ledger resets stale terms. A rendered run with `godot -s tests/trade_ui.gd -- --preview` also writes example screenshots to Godot's user directory. The fixture supplies berth transitions. A separate program journey should establish them through a real flight.

## Choices to evaluate

The examples use the ledger's integer grams, milli-credits, whole-second deadlines and joules. Fractional kilograms are accepted down to one gram without rounding. A blank deadline requests no expiry. A whole credit per kg equals one milli-credit per gram. Changing those units would require a ledger migration. Eight rows fit the current history viewport and paging exposes every record. Future designs could add a search field for long ledgers or present an account selector with explicit role permissions in a multiplayer campaign. Neither change is a condition for using the sandbox.

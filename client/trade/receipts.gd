extends RefCounted

const Units = preload("res://client/trade/units.gd")


# Every successful command or automatic event advances the ledger revision.
# Merge both streams by revision, preserving the exact order within a second.
static func chronological(state: Dictionary) -> Array:
	var entries := []
	entries.resize(state.revision)
	for receipt in state.receipts.values():
		entries[receipt.revision - 1] = receipt
	var event_index := 0
	for i in entries.size():
		if entries[i] == null:
			entries[i] = state.events[event_index]
			event_index += 1
	entries.reverse()
	return entries


static func details(exchange, receipt: Dictionary) -> Dictionary:
	var record := {}
	if not receipt.has("revision"):
		if receipt.kind == "batch":
			record["Batch"] = str(receipt.batch)
			var job: Dictionary = exchange.state.jobs[receipt.id]
			record["Recipe"] = job.recipe.capitalize()
			record["Workshop"] = job.port.capitalize()
			record["Energy"] = "%d J" % job.batch_j
		else:
			record["Refund"] = Units.cash(receipt.refund_mcr)
		return record
	var args: Array = exchange.request(receipt.id)[1]
	match receipt.kind:
		"bind":
			record["Vessel"] = args[0]
			record["Payload"] = args[1].capitalize()
			record["Port"] = args[2].capitalize()
		"locate":
			record["Vessel"] = args[0]
			record["Location"] = args[1].capitalize() if args[1] else "In transit"
		"accept", "reserve":
			var c: Dictionary = exchange.state.contracts[receipt.id]
			record["Source"] = args[0] if receipt.kind == "accept" else args[0].capitalize()
			record["Destination"] = c.destination.capitalize()
			record["Cargo"] = c.cargo_id.capitalize()
			record["Quantity"] = Units.kg(receipt.grams)
			record["Price"] = "%d cr/kg" % c.price_mcr_g
			record["Held"] = Units.cash(receipt.escrow_mcr)
			record["Split loads"] = "Allowed" if c.partial else "No"
		"load":
			record["Shipment"] = args[0]
			record["Vessel"] = args[1]
			record["Quantity"] = Units.kg(receipt.grams)
		"deliver":
			record["Shipment"] = receipt.contract_id
			record["Vessel"] = receipt.tag
			record["Destination"] = receipt.destination.capitalize()
			record["Cargo"] = receipt.cargo_id.capitalize()
			record["Quantity"] = Units.kg(receipt.grams)
			record["Paid"] = Units.cash(receipt.paid_mcr)
			record["Held"] = Units.cash(receipt.escrow_mcr)
		"cancel":
			record["Cancelled"] = args[0]
			if receipt.has("refund_mcr"):
				record["Refund"] = Units.cash(receipt.refund_mcr)
		"refill":
			record["Vessel"] = args[0]
			record["Cargo"] = args[1].capitalize()
			record["Quantity"] = Units.kg(args[2])
		"unload":
			record["Vessel"] = args[0]
			record["Quantity"] = Units.kg(args[1]) if args[1] else "All free cargo"
		"lose":
			record["Vessel"] = args[0]
			record["Cargo"] = receipt.cargo_id.capitalize()
			record["Lost"] = Units.kg(receipt.grams)
		"order":
			record["Order"] = "%s at %s" % [args[0].capitalize(), args[1].capitalize()]
			record["Account"] = args[2].capitalize()
			record["Cargo"] = args[3].capitalize()
			record["Quantity"] = Units.kg(args[4])
			record["Limit"] = "%d cr/kg" % args[5]
			record["Initial fills"] = str(receipt.fills.size())
			record["Held"] = Units.cash(receipt.escrow_mcr)
		"shore":
			record["Workshop"] = receipt.port.capitalize()
			record["Vessel"] = receipt.tag
			record["Supplied"] = "%d J" % receipt.joules
		"charge":
			record["Workshop"] = args[0].capitalize()
			record["Added"] = "%d J" % args[1]
		"produce":
			record["Workshop"] = args[0].capitalize()
			record["Recipe"] = args[1].capitalize()
			record["Batches"] = str(args[2])
	return record

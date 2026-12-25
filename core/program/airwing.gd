extends RefCounted
## Physical aircraft, their commissioning epochs and their cargo custody.
## One model per live aircraft. The exchange remains authoritative for grams.
const Aircraft = preload("res://core/aviation/aircraft.gd")
const Exchange = preload("res://core/trade/exchange.gd")
const DESTINATIONS := {"shoal": 6000000, "alder": 6000000, "tender": 0}
const VERSION := "air-wing/1"
var models := []
var epochs := []
var selected := -1


static func add_ports(setup: Dictionary) -> Dictionary:
	for id in DESTINATIONS:
		if not setup.ports.has(id):
			setup.ports[id] = {"stock_g": {}, "capacity_g": {}, "energy_j": 0}
			setup.balance_mcr[id] = DESTINATIONS[id]
	return setup


static func upgrade(raw: Variant) -> Variant:
	if not raw is Dictionary or not raw.get("setup") is Dictionary:
		return raw
	var data: Dictionary = raw.duplicate()
	var setup = Exchange._wire(data.setup, false)
	if not setup.get("ports") is Dictionary or not setup.get("balance_mcr") is Dictionary:
		return raw
	data.setup = Exchange._wire(add_ports(setup), true)
	return data


static func tag(i: int) -> String:
	return "air-%d" % (i + 1)


func active() -> Aircraft:
	return models[selected] if selected >= 0 else null


func port(i: int) -> String:
	var s: Dictionary = models[i].state
	if s.surface != "deck":
		return ""
	# Report a real support point at the current pose. A last-tick wheel
	# contact as the plane leaves an edge cannot settle a new contract.
	var actual := Aircraft.Contact.loads(s, Aircraft.Axes.basis(s.attitude))
	return s.deck_id if actual.surface == "deck" and actual.deck_id == s.deck_id else ""


func create(exchange: Exchange, epoch: float, cargo: String, origin: String, destination: String) -> bool:
	if not Exchange.CARGO_G.has(cargo):
		return false
	var decks := Aircraft.DECKS.duplicate(true)
	var start := decks.find_custom(func(d): return d.id == origin)
	if start < 0:
		return false
	decks.push_front(decks.pop_at(start))
	var plane := Aircraft.new()
	if not plane.configure({"payload_kg": Exchange.CARGO_G[cargo] * 0.001, "decks": decks}):
		return false
	if destination != "":
		var end := decks.find_custom(func(d): return d.id == destination)
		if end < 0 or not plane.command("destination", end):
			return false
	if not plane.command("secure") or not plane.command("auto_secure", 1.0):
		return false
	if not exchange.bind(tag(models.size()), cargo, origin).ok:
		return false
	selected = models.size()
	models.append(plane)
	epochs.append(epoch)
	return true


func advance(seconds: float, already_flown: int) -> void:
	for i in models.size():
		if i != already_flown:
			models[i].advance(seconds)


func secured() -> bool:
	return models.all(func(plane): return plane.state.secured)


func handover(i: int, exchange: Exchange) -> void:
	# A flight may have multiple consignments. The design ledger accounts
	# for total loaded cargo over the aircraft's life, including each refill.
	var s: Dictionary = models[i].state
	var payload := exchange.cargo_g(tag(i)) * 0.001
	var delta: float = payload - s.payload_kg
	if delta < 0.0:
		s.delivered_kg -= delta
		s.delivery_deck = port(i)
	elif delta > 0.0:
		s.design.payload_kg += delta
	s.payload_kg = payload
	s.mass_kg += delta
	models[i]._readouts()


func orders(exchange: Exchange, i: int) -> Array:
	var result := []
	for c in exchange.state.contracts.values():
		if c.status == "open" and c.tag == tag(i):
			result.append(c)
	return result


static func error(key: String) -> Dictionary:
	return {"ok": false, "reason": key}


func salvage(exchange: Exchange) -> Dictionary:
	var plane := active()
	if not plane:
		return error("pod")
	var candidate := Aircraft.new()
	if not candidate.restore(plane.snapshot()) or not candidate.command("recover"):
		return error("location")
	# Rescue crews move the physical lot into a tender. Replay into a new
	# exchange first so cancellation and custody change succeed together.
	var ledger := Exchange.new()
	if not ledger.restore(exchange.snapshot()):
		return error("archive")
	for c in orders(ledger, selected):
		if not ledger.cancel(_instruction(ledger), c.id).ok:
			return error("contract")
	var pod := tag(selected)
	if not ledger.locate(_instruction(ledger), pod, "tender").ok:
		return error("location")
	var receipt := ledger.unload(_instruction(ledger), pod)
	if not receipt.ok or not ledger.locate(_instruction(ledger), pod, "").ok:
		return error("transfer")
	if not exchange.restore(ledger.snapshot()):
		return error("archive")
	plane.state = candidate.state
	return receipt


static func _instruction(ledger: Exchange) -> String:
	var number: int = ledger.state.revision
	while ledger.state.receipts.has("rescue/" + str(number)):
		number += 1
	return "rescue/" + str(number)


func snapshot() -> Dictionary:
	return {"schema": VERSION, "epochs": epochs.duplicate(), "selected": selected,
		"models": models.map(func(p): return p.snapshot())}


static func _handovers(exchange: Exchange) -> Dictionary:
	# Exchange.restore replays the journal and rebuilds these receipts.
	# Scan it once for all aircraft, including all partial consignments.
	var by_airframe := {}
	for item in exchange.state.receipts.values():
		if item.kind not in ["unload", "deliver"] or not item.tag.begins_with("air-"):
			continue
		if not by_airframe.has(item.tag):
			by_airframe[item.tag] = {"delivered_g": 0, "recovered_g": 0, "deck": ""}
		var record: Dictionary = by_airframe[item.tag]
		if item.kind == "unload" and item.port == "tender":
			record.recovered_g += item.grams
		else:
			record.delivered_g += item.grams
			record.deck = item.port if item.kind == "unload" else item.destination
	return by_airframe


static func _matches(exchange: Exchange, receipts: Dictionary, id: String, created: float, s: Dictionary, people: float) -> bool:
	var key := "bind/" + id
	var bind_order := exchange.request(key)
	if bind_order.is_empty() or bind_order[0] != "bind" or bind_order[1][0] != id:
		return false
	if exchange.state.receipts[key].time_s != floori(created):
		return false
	var decks := Aircraft.DECKS.duplicate(true)
	var origin := decks.find_custom(func(d): return d.id == bind_order[1][2])
	if origin < 0:
		return false
	decks.push_front(decks.pop_at(origin))
	# Compare the as-built configuration, not the current weather or fuel.
	var design := Aircraft.DEFAULTS.duplicate(true)
	design.decks = decks
	design.dry_kg += people
	design.payload_kg = s.design.payload_kg
	if s.design != design:
		return false
	var record: Dictionary = receipts.get(id, {})
	return s.delivery_deck == record.get("deck", "") \
		and absf(s.recovered_kg - record.get("recovered_g", 0) * 0.001) < 1e-8 \
		and absf(s.delivered_kg - record.get("delivered_g", 0) * 0.001) < 1e-8


func restore(raw: Variant, exchange: Exchange, epoch: float, manifest = null) -> bool:
	if not raw is Dictionary or not raw.get("schema") is String or raw.schema != VERSION:
		return false
	if not raw.get("models") is Array or not raw.get("epochs") is Array or raw.models.size() != raw.epochs.size():
		return false
	var cursor = raw.get("selected")
	if not Aircraft._finite(cursor) or cursor != int(cursor) or cursor < (-1 if raw.models.is_empty() else 0) or cursor >= raw.models.size():
		return false
	var handovers := _handovers(exchange)
	var candidate = get_script().new()
	for i in raw.models.size():
		var created = raw.epochs[i]
		var plane := Aircraft.new()
		if not Aircraft._finite(created) or created < 0 or created > epoch or not plane.restore(raw.models[i]):
			return false
		var represented: float = plane.state.tick * Aircraft.DT + plane.state.partial_tick * Aircraft.DT
		if absf(epoch - created - represented) >= Aircraft.DT:
			return false
		if not exchange.state.pods.has(tag(i)):
			return false
		var pod: Dictionary = exchange.state.pods[tag(i)]
		candidate.models.append(plane)
		if pod.lost or candidate.port(i) != pod.port or absf(plane.state.payload_kg - exchange.cargo_g(tag(i)) * 0.001) > 1e-8:
			return false
		var kg: float = manifest.supported_kg(tag(i)) if manifest else 0.0
		if not _matches(exchange, handovers, tag(i), created, plane.state, kg):
			return false
		candidate.epochs.append(float(created))
	models = candidate.models
	epochs = candidate.epochs
	selected = int(cursor)
	return true

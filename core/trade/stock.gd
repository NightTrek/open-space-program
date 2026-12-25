extends RefCounted
## Physical inventory. All mass is in integer grams and all cash in
## milli-credits. Aggregate overflow checks use the engine's integer range.

const INT_MAX := 0x7fffffffffffffff
const CARRIER := "carrier"
const CARGO_G := {"empty": 0, "filters": 200000, "survey": 500000, "relay": 1400000}

var state: Dictionary
var _initial: Dictionary


static func defaults() -> Dictionary:
	var ports := {}
	for port in ["cairn", "loom", "skein", "orra"]:
		ports[port] = {"stock_g": {}, "capacity_g": {}, "energy_j": 0}
	ports.cairn.stock_g = {"filters": 260000, "survey": 500000, "relay": 1400000, "feed": 500000}
	ports.cairn.energy_j = 360000
	ports.skein.stock_g = {"feed": 300000}
	ports.skein.energy_j = 180000
	return {
		"ports": ports,
		"balance_mcr": {"carrier": 0, "cairn": 8000000, "loom": 6000000,
			"skein": 6000000, "orra": 6000000},
		"recipes": {
			"filters": {"input_g": {"feed": 100000}, "output_g": {"filters": 65000, "waste": 35000},
				"duration_s": 600, "power_w": 100},
			"survey": {"input_g": {"feed": 250000}, "output_g": {"survey": 200000, "waste": 50000},
				"duration_s": 750, "power_w": 200},
			"relay": {"input_g": {"feed": 500000}, "output_g": {"relay": 400000, "waste": 100000},
				"duration_s": 900, "power_w": 300},
		}
	}


static func _label(s: Variant) -> bool:
	return (s is String or s is StringName) and not String(s).is_empty()


static func _natural(n: Variant) -> bool:
	return n is int and n >= 0


static func _total(values: Variant) -> int:
	if not values is Dictionary:
		return -1
	var total := 0
	for key in values:
		if not _label(key) or not _natural(values[key]) or values[key] > INT_MAX - total:
			return -1
		total += values[key]
	return total


static func _valid_setup(config: Variant) -> bool:
	if not config is Dictionary or not config.get("ports") is Dictionary or not config.get("recipes") is Dictionary:
		return false
	if _total(config.get("balance_mcr")) < 0 or not config.balance_mcr.has(CARRIER):
		return false
	var total := 0
	for port in config.ports:
		var data: Variant = config.ports[port]
		if not _label(port) or not config.balance_mcr.has(port) or not data is Dictionary:
			return false
		if not _natural(data.get("energy_j")) or not data.get("capacity_g") is Dictionary:
			return false
		var stock := _total(data.get("stock_g"))
		if stock < 0 or stock > INT_MAX - total:
			return false
		total += stock
		for cargo in data.capacity_g:
			var capacity: Variant = data.capacity_g[cargo]
			if not _label(cargo) or not _natural(capacity) or capacity < data.stock_g.get(cargo, 0):
				return false
	for key in config.recipes:
		var recipe: Variant = config.recipes[key]
		if not _label(key) or not recipe is Dictionary:
			return false
		var input := _total(recipe.get("input_g"))
		if input <= 0 or input != _total(recipe.get("output_g")):
			return false
		if not _natural(recipe.get("duration_s")) or not _natural(recipe.get("power_w")):
			return false
		if recipe.duration_s == 0 or recipe.power_w == 0 or recipe.duration_s > INT_MAX / recipe.power_w:
			return false
	return true


# JSON writers may reorder dictionary keys. Stable issuance order keeps
# lot identities and custody reproducible after save/restore.
static func _sorted(values: Dictionary) -> Array:
	var keys := []
	for key in values:
		keys.append(String(key))
	keys.sort()
	return keys


func _seed(config: Dictionary) -> void:
	_initial = config.duplicate(true)
	state = {"clock_s": 0, "revision": 0, "ports": {}, "balance_mcr": config.balance_mcr.duplicate(),
		"pods": {}, "contracts": {}, "orders": {}, "jobs": {}, "lots": {}, "next_lot": 1,
		"receipts": {}, "fills": [], "events": [], "lost_g": 0, "introduced_g": 0}
	for port in _sorted(config.ports):
		var data: Dictionary = config.ports[port]
		state.ports[port] = {"capacity_g": data.capacity_g.duplicate(), "energy_j": data.energy_j,
			"reserved_space_g": {}, "queue": []}
		for cargo in _sorted(data.stock_g):
			var grams: int = data.stock_g[cargo]
			_issue(cargo, grams, port, "", "stock/" + port)
			state.introduced_g += grams


func _issue(cargo: String, grams: int, port: String, tag: String, origin: String) -> void:
	if grams > 0:
		_put({"cargo_id": cargo, "grams": grams, "port": port, "tag": tag, "owner": CARRIER,
			"reservation": "", "origin": origin, "parent": "", "quality": "standard"})


func _put(lot: Dictionary) -> void:
	var id := "lot-%d" % state.next_lot
	state.next_lot += 1
	lot.id = id
	state.lots[id] = lot


static func _matches(lot: Dictionary, query: Dictionary) -> bool:
	for field in query:
		if lot[field] != query[field]:
			return false
	return true


func _grams(query: Dictionary) -> int:
	var total := 0
	for lot in state.lots.values():
		if _matches(lot, query):
			total += lot.grams
	return total


# Caller checks stock and receiving capacity before any change. Splitting
# consumes the old lot and issues two children bearing its parent ID.
func _move(query: Dictionary, grams: int, changes: Dictionary, consume := false) -> void:
	for key in state.lots.keys():
		if grams == 0:
			break
		var lot: Dictionary = state.lots[key]
		if not _matches(lot, query):
			continue
		var amount := mini(grams, lot.grams)
		if amount < lot.grams:
			state.lots.erase(key)
			lot.parent = key
			var remainder := lot.duplicate()
			remainder.grams -= amount
			_put(remainder)
			lot.grams = amount
			_put(lot)
		if consume:
			state.lots.erase(lot.id)
		else:
			lot.merge(changes, true)
		grams -= amount
	assert(grams == 0)


func cargo_g(tag: String) -> int:
	return _grams({"tag": tag}) if not tag.is_empty() else 0


func free_cargo_g(tag: String) -> int:
	return _grams({"tag": tag, "reservation": ""}) if not tag.is_empty() else 0


func available_g(port: String, cargo_id: String, owner := "") -> int:
	if port.is_empty():
		return 0
	var query := {"port": port, "cargo_id": cargo_id, "reservation": ""}
	if not owner.is_empty():
		query.owner = owner
	return _grams(query)


func room_g(port: String, cargo_id: String) -> int:
	var store: Dictionary = state.ports[port]
	var occupied := _grams({"port": port, "cargo_id": cargo_id})
	return store.capacity_g.get(cargo_id, INT_MAX) - occupied - store.reserved_space_g.get(cargo_id, 0)


func _can_load(tag: String, cargo: String, grams: int) -> bool:
	var aboard := cargo_g(tag)
	var pod: Dictionary = state.pods[tag]
	return (aboard == 0 or pod.cargo_id == cargo) and (pod.capacity_g < 0 or pod.capacity_g - aboard >= grams)


func _bind(tag: String, cargo_id: String, port: String, capacity_g: int) -> String:
	if tag.is_empty() or state.pods.has(tag) or not state.ports.has(port) or not CARGO_G.has(cargo_id):
		return "invalid_pod"
	var grams: int = CARGO_G[cargo_id]
	if capacity_g < -1 or (capacity_g >= 0 and grams > capacity_g):
		return "capacity"
	if state.introduced_g > INT_MAX - grams:
		return "overflow"
	# Commissioning records cargo already fitted by the yard. Refilling an
	# existing pod goes through _transfer and consumes real warehouse stock.
	state.pods[tag] = {"cargo_id": cargo_id, "port": port, "capacity_g": capacity_g, "lost": false}
	state.introduced_g += grams
	_issue(cargo_id, grams, "", tag, "commission/" + tag)
	return ""


func _locate(tag: String, port: String) -> String:
	if not state.pods.has(tag) or state.pods[tag].lost:
		return "pod"
	if not port.is_empty() and not state.ports.has(port):
		return "location"
	state.pods[tag].port = port
	return ""


func _transfer(tag: String, cargo: String, grams: int, outbound: bool, result: Dictionary) -> String:
	if not state.pods.has(tag) or state.pods[tag].lost:
		return "pod"
	var pod: Dictionary = state.pods[tag]
	if pod.port.is_empty():
		return "location"
	if outbound:
		if grams <= 0 or available_g(pod.port, cargo, CARRIER) < grams:
			return "stock"
		if not _can_load(tag, cargo, grams):
			return "capacity"
		_move({"owner": CARRIER, "port": pod.port, "cargo_id": cargo, "reservation": ""},
			grams, {"port": "", "tag": tag})
		pod.cargo_id = cargo
	else:
		var query := {"tag": tag, "reservation": ""}
		var free := _grams(query)
		if grams == 0:
			grams = free
		if grams <= 0 or grams > free:
			return "stock"
		if room_g(pod.port, pod.cargo_id) < grams:
			return "capacity"
		_move(query, grams, {"tag": "", "port": pod.port})
	# Record what actually moved. An unload request of zero means the free
	# stock, which can differ from both the total mass and the requested lot.
	result.tag = tag
	result.port = pod.port
	result.grams = grams
	result.cargo_id = pod.cargo_id
	return ""


func totals() -> Dictionary:
	var escrow := 0
	for book in [state.orders, state.contracts]:
		for item in book.values():
			escrow += item.escrow_mcr
	return {"inventory_g": _grams({}), "lost_g": state.lost_g, "introduced_g": state.introduced_g,
		"cash_mcr": _total(state.balance_mcr), "escrow_mcr": escrow,
		"initial_cash_mcr": _total(_initial.balance_mcr)}

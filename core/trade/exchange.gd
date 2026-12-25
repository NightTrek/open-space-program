extends "res://core/trade/workshop.gd"
## One branch-local exchange. A command ID identifies an immutable request,
## including any expected inventory revision. Replays return receipt copies.

const SCHEMA := "exchange-g-mcr-s/1"
const SIGNATURES := {
	"bind": "sssi", "locate": "ss", "refill": "ssi", "unload": "si", "lose": "s",
	"accept": "ssiibi", "reserve": "sssiiib", "load": "ss", "deliver": "si",
	"cancel": "s", "order": "ssssiii", "produce": "ssi", "charge": "si", "shore": "ssi",
}
var _journal := []
var _requests := {}


func _init() -> void:
	configure(defaults())


func configure(config: Dictionary) -> bool:
	if not _valid_setup(config):
		return false
	_seed(config)
	_journal = []
	_requests = {}
	return true


# Return copies so inspectors can format terms without changing future replay.
func recipes() -> Dictionary:
	return _initial.recipes.duplicate(true)


func request(id: String) -> Array:
	return _requests.get(id, []).duplicate(true)


# Total inertial cargo mass at a real port, including other owners, held
# consignments and unprocessed workshop inputs. Never count pods in transit.
func port_mass_g(port: String) -> int:
	return _grams({"port": port}) if state.ports.has(port) else 0


func bind(tag: String, cargo_id: String, port := "cairn", capacity_g := -1) -> Dictionary:
	return submit("bind/" + tag, "bind", [tag, cargo_id, port, capacity_g])


func locate(id: String, tag: String, port: String) -> Dictionary:
	return submit(id, "locate", [tag, port])


func refill(id: String, tag: String, cargo_id: String, grams: int) -> Dictionary:
	return submit(id, "refill", [tag, cargo_id, grams])


func unload(id: String, tag: String, grams := 0) -> Dictionary:
	return submit(id, "unload", [tag, grams])


func lose(id: String, tag: String) -> Dictionary:
	return submit(id, "lose", [tag])


func accept(id: String, tag: String, destination: String, price_mcr_g := 3,
		deadline_s := -1, partial := true, grams := 0) -> Dictionary:
	return submit(id, "accept", [tag, destination, price_mcr_g, deadline_s, partial, grams])


func reserve(id: String, origin: String, destination: String, cargo_id: String, grams: int,
		price_mcr_g := 3, deadline_s := -1, partial := true) -> Dictionary:
	return submit(id, "reserve", [origin, destination, cargo_id, grams, price_mcr_g, deadline_s, partial])


func load_contract(id: String, contract_id: String, tag: String) -> Dictionary:
	return submit(id, "load", [contract_id, tag])


func deliver(id: String, contract_id: String, grams := 0) -> Dictionary:
	return submit(id, "deliver", [contract_id, grams])


func cancel(id: String, contract_id: String) -> Dictionary:
	return submit(id, "cancel", [contract_id])


func order(id: String, side: String, port: String, account: String, cargo_id: String,
		grams: int, price_mcr_g: int, deadline_s := -1) -> Dictionary:
	return submit(id, "order", [side, port, account, cargo_id, grams, price_mcr_g, deadline_s])


func produce(id: String, port: String, recipe: String, batches := 1) -> Dictionary:
	return submit(id, "produce", [port, recipe, batches])


func charge(id: String, port: String, joules: int) -> Dictionary:
	return submit(id, "charge", [port, joules])


static func _valid_args(kind: String, args: Array) -> bool:
	if not SIGNATURES.has(kind):
		return false
	var signature: String = SIGNATURES[kind]
	if args.size() != signature.length():
		return false
	for i in args.size():
		match signature[i]:
			"s":
				if not args[i] is String:
					return false
			"i":
				if not args[i] is int:
					return false
			"b":
				if not args[i] is bool:
					return false
	return true


func _apply(id: String, kind: String, a: Array, result: Dictionary) -> String:
	match kind:
		"bind": return _bind(a[0], a[1], a[2], a[3])
		"locate": return _locate(a[0], a[1])
		"refill": return _transfer(a[0], a[1], a[2], true, result)
		"unload": return _transfer(a[0], "", a[1], false, result)
		"lose": return _lose(a[0], result)
		"accept": return _contract(id, "", a[0], a[1], "", a[5], a[2], a[3], a[4], result)
		"reserve": return _contract(id, a[0], "", a[1], a[2], a[3], a[4], a[5], a[6], result)
		"load": return _load(a[0], a[1], result)
		"deliver": return _deliver(a[0], a[1], result)
		"cancel": return _cancel_job(a[0]) if state.jobs.has(a[0]) else _cancel(a[0], result)
		"order": return _order(id, a[0], a[1], a[2], a[3], a[4], a[5], a[6], result)
		"produce": return _produce(id, a[0], a[1], a[2])
		"charge": return _charge(a[0], a[1])
		"shore":
			var pod: Dictionary = state.pods.get(a[0], {})
			var port: Dictionary = state.ports.get(a[1], {})
			if pod.is_empty() or pod.lost or port.is_empty() or pod.port != a[1]:
				return "location"
			if a[2] <= 0 or a[2] > port.energy_j:
				return "energy"
			port.energy_j -= a[2]
			result.tag = a[0]
			result.port = a[1]
			result.joules = a[2]
			_update_queue(port)
			return ""
	return "command"


# Same-epoch commands commit independently in stable ID order.
func submit_batch(commands: Dictionary) -> Dictionary:
	var replies := {}
	for key in commands:
		if not _label(key):
			return {"ok": false, "reason": "command"}
	for id in _sorted(commands):
		var cmd: Variant = commands[id]
		if not cmd is Dictionary or not cmd.get("kind") is String or not cmd.get("args") is Array \
				or not cmd.get("expected_revision", -1) is int:
			replies[id] = {"ok": false, "reason": "command"}
		else:
			replies[id] = submit(id, cmd.kind, cmd.args, cmd.get("expected_revision", -1))
	return replies


func submit(id: String, kind: String, args: Array, expected_revision := -1) -> Dictionary:
	if id.is_empty() or not _valid_args(kind, args):
		return {"ok": false, "reason": "command"}
	var request := [kind, args.duplicate(), expected_revision]
	if _requests.has(id):
		if _requests[id] != request:
			return {"ok": false, "reason": "id_conflict"}
		return state.receipts[id].duplicate(true)
	if expected_revision != -1 and expected_revision != state.revision:
		return {"ok": false, "reason": "stale"}
	var receipt := {"ok": true, "reason": "", "id": id, "kind": kind, "time_s": state.clock_s}
	var error := _apply(id, kind, args, receipt)
	if not error.is_empty():
		return {"ok": false, "reason": error}
	state.revision += 1
	receipt.revision = state.revision
	_requests[id] = request
	state.receipts[id] = receipt
	_journal.append([state.clock_s, id, kind, args.duplicate(), expected_revision])
	return receipt.duplicate(true)


# Godot's JSON parser converts numbers to doubles. Encode integers as decimal
# strings with a prefix, and escape that prefix on user strings. This preserves
# every int64 gram, credit and epoch, including values above 2^53.
static func _wire(value: Variant, encode: bool) -> Variant:
	if value is Dictionary:
		var out := {}
		for key in value:
			out[key] = _wire(value[key], encode)
		return out
	if value is Array:
		var out := []
		for item in value:
			out.append(_wire(item, encode))
		return out
	if value is int and encode:
		return "@" + str(value)
	if value is String and value.begins_with("@"):
		if encode:
			return "@" + value
		var text: String = value.substr(1)
		if text.begins_with("@"):
			return text
		if text.is_valid_int() and str(text.to_int()) == text:
			return text.to_int()
		return null
	return value


func snapshot() -> Dictionary:
	return {"schema": SCHEMA, "setup": _wire(_initial, true), "clock_s": _wire(state.clock_s, true),
		"commands": _wire(_journal, true)}


func restore(data: Variant) -> bool:
	if not data is Dictionary or data.size() != 4 or not data.get("schema") is String or data.schema != SCHEMA:
		return false
	var clock: Variant = _wire(data.get("clock_s"), false)
	if not _natural(clock) or not data.get("setup") is Dictionary or not data.get("commands") is Array:
		return false
	var candidate = load("res://core/trade/exchange.gd").new()
	if not candidate.configure(_wire(data.setup, false)):
		return false
	for raw in data.commands:
		if not raw is Array or raw.size() != 5:
			return false
		var entry: Array = _wire(raw, false)
		if not _natural(entry[0]) or not _label(entry[1]) or not _label(entry[2]):
			return false
		if not entry[3] is Array or not entry[4] is int or candidate.state.receipts.has(entry[1]):
			return false
		if not candidate.advance_to(entry[0]) or not candidate.submit(entry[1], entry[2], entry[3], entry[4]).ok:
			return false
	if not candidate.advance_to(clock):
		return false
	state = candidate.state
	_initial = candidate._initial
	_journal = candidate._journal
	_requests = candidate._requests
	return true

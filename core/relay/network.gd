extends RefCounted
## Advisory ship systems. These loads never change vehicle guidance or the
## cargo ledger. The campaign supplies a single absolute clock for all ships.

const Geometry = preload("res://core/relay/geometry.gd")
const Power = preload("res://core/relay/power.gd")
const Links = preload("res://core/relay/links.gd")
const Paths = preload("res://core/routes/paths.gd")
const Schema = preload("res://core/relay/schema.gd")
const Values = preload("res://core/storage/values.gd")
const SCHEMA := "relay-log/1"
const SAMPLE_BYTES := 65536

var state := {"schema": SCHEMA, "clock_s": 0.0, "nodes": {}, "hubs": {}, "light_delay": true,
	"observations": {}, "in_flight": [], "received": [], "next_id": 1,
	"commands": {}, "pending": []}


func _init() -> void:
	var cairn := Geometry.circle("vela", Paths.BODIES.vela.radius_m, 0.0, 0.0, 0.0)
	var loom := Geometry.parked(Paths.orbit("vela", 1800000.0, 0.75, 0.0))
	state.hubs = {"cairn": {"track": [cairn], "radio": Links.radio()},
		"loom": {"track": [loom], "radio": Links.radio(true)}}


func _current(epoch: float) -> bool:
	return is_finite(epoch) and epoch == state.clock_s


func register(tag: String, ship, route, epoch_s: float) -> bool:
	if not tag or state.nodes.has(tag) or state.hubs.has(tag) or not ship or ship.state.is_empty():
		return false
	if not _current(epoch_s):
		return false
	state.nodes[tag] = {"track": Geometry.track(ship, route, epoch_s),
		"radio": Links.radio(), "loads": Power.LOADS.duplicate(true), "queue": [],
		"capacity_j": 36000.0, "charge_j": 36000.0, "initial_j": 36000.0, "solar_w": 180.0,
		"generated_j": 0.0, "consumed_j": 0.0, "curtailed_j": 0.0, "unserved_j": 0.0, "removed_j": 0.0}
	return true


func track(tag: String, ship, route, epoch_s: float) -> bool:
	if not _current(epoch_s) or not state.nodes.has(tag) or not ship or ship.state.is_empty():
		return false
	var node: Dictionary = state.nodes[tag]
	# Reuse a cached set of eclipse crossings while the same committed arc
	# remains active. A changed destination or cancellation replaces the track.
	if route != null and route.state.phase in ["transfer", "waiting"]:
		var tail: Dictionary = node.track.back()
		var finish: Dictionary = route.state.plan.end_orbit
		if node.track.size() > 1 and tail.start_s == finish.epoch_s and tail.primary == finish.primary:
			return true
	node.track = Geometry.track(ship, route, epoch_s)
	return true


func track_loom(loom, epoch_s: float) -> bool:
	if not _current(epoch_s) or not loom or loom.state.is_empty():
		return false
	state.hubs.loom.track = Geometry.craft(loom, epoch_s)
	return true


func inspect(tag: String) -> Dictionary:
	if not state.nodes.has(tag):
		return {}
	var node: Dictionary = state.nodes[tag]
	var power := Power.status(node, state.clock_s)
	var bits := float(SAMPLE_BYTES) * 8.0
	if not node.queue.is_empty():
		bits = state.observations[node.queue.front()].remaining_bits
	power.position = Geometry.position(node.track, state.clock_s)
	power.link = Links.route(state, tag, state.clock_s, bits)
	power.queue_size = node.queue.size()
	return power


static func _error(why: String) -> Dictionary:
	return {"ok": false, "reason": why}


static func _ok() -> Dictionary:
	return {"ok": true, "reason": ""}


static func _capacity(node: Dictionary, joules: float) -> void:
	node.capacity_j = joules
	node.removed_j += maxf(0.0, node.charge_j - joules)
	node.charge_j = minf(node.charge_j, joules)


func submit(tag: String, kind: String, args: Array) -> Dictionary:
	if not state.nodes.has(tag):
		return _error("Select a vessel.")
	var node: Dictionary = state.nodes[tag]
	match kind:
		"power":
			if args.size() != 3 or not Values.nonnegative(args[0]) or not Values.nonnegative(args[1]):
				return _error("Use nonnegative solar power and capacity.")
			if not Schema.loads(args[2]):
				return _error("Enter nonnegative watts and whole priorities for each load.")
			node.loads = args[2].duplicate(true)
			node.solar_w = float(args[0])
			_capacity(node, float(args[1]))
		"load":
			if args.size() != 4 or not args[0] is String or not node.loads.has(args[0]):
				return _error("Select an installed load.")
			if not Values.nonnegative(args[1]) or not Values.integer(args[2]) or not args[3] is bool:
				return _error("Use nonnegative watts and a whole priority.")
			var updated: Dictionary = node.loads.duplicate()
			updated[args[0]] = {"watts": float(args[1]), "priority": int(args[2]), "enabled": args[3]}
			if not is_finite(Power.demand({"loads": updated})):
				return _error("Total demand exceeds numerical precision.")
			node.loads = updated
		"array":
			if args.size() != 1 or not Values.nonnegative(args[0]):
				return _error("Use a nonnegative solar power rating.")
			node.solar_w = float(args[0])
		"battery":
			if args.size() != 1 or not Values.nonnegative(args[0]):
				return _error("Use a nonnegative battery capacity.")
			_capacity(node, float(args[0]))
		"radio":
			if args.size() != 6:
				return _error("Provide radio state, repeater, pointing, range, data rate and band.")
			var radio := {"enabled": args[0], "repeater": args[1], "pointed": args[2],
				"range_m": args[3], "rate_bps": args[4], "band": args[5]}
			if not Schema.radio(radio):
				return _error("Choose a band, nonnegative range and positive data rate.")
			node.radio = radio
		"loom", "delay":
			if args.size() != 1 or not args[0] is bool:
				return _error("Choose on or off.")
			if kind == "loom":
				state.hubs.loom.radio.enabled = args[0]
			else:
				state.light_delay = args[0]
		"remote":
			if args.size() != 2 or not args[0] is bool or not Values.nonnegative(args[1]) or args[1] <= state.clock_s:
				return _error("Choose a science switch state and a future expiry.")
			var id := "uplink/%d" % state.next_id
			while state.commands.has(id):
				state.next_id += 1
				id = "uplink/%d" % state.next_id
			state.next_id += 1
			state.commands[id] = {"tag": tag, "enabled": args[0], "issued_s": state.clock_s,
				"deadline_s": float(args[1]), "status": "queued", "sent_s": -1.0, "arrival_s": -1.0, "path": []}
			state.pending.append(id)
			_commands(state.clock_s)
			return {"ok": true, "reason": "", "id": id}
		"observe":
			if args.size() != 2 or not args[0] is String or not Values.positive_integer(args[1]):
				return _error("Choose an instrument and a positive number of bytes.")
			var id := "measurement/%d" % state.next_id
			while state.observations.has(id):
				state.next_id += 1
				id = "measurement/%d" % state.next_id
			var result := observe(id, tag, args[0], {"size_bytes": args[1], "method": "Onboard survey"})
			if result.ok:
				state.next_id += 1
			return result
		_:
			return _error("Unknown system setting.")
	_commands(state.clock_s)
	if not node.queue.is_empty() and not inspect(tag).link.ok:
		state.observations[node.queue.front()].status = "queued"
	return _ok()


# Field observations carry metadata. A returned specimen remains in the
# surface and custody ledgers, never in the communications queue.
func observe(id: String, tag: String, kind: String, details := {}) -> Dictionary:
	if not id or not kind or not state.nodes.has(tag) or not Values.metadata(details):
		return _error("A measurement needs an identity, source and valid field data.")
	var bytes: Variant = details.get("size_bytes", SAMPLE_BYTES)
	if not Values.positive_integer(bytes):
		return _error("Observation size must be a positive whole number of bytes.")
	if state.observations.has(id):
		var existing: Dictionary = state.observations[id]
		if existing.tag != tag or existing.kind != kind or not Values.same(existing.details, details):
			return _error("This observation ID already identifies different data.")
		return {"ok": true, "reason": "", "id": id, "duplicate": true}
	var node: Dictionary = state.nodes[tag]
	var p := Geometry.position(node.track, state.clock_s)
	var light := Power.status(node, state.clock_s)
	state.observations[id] = {"id": id, "tag": tag, "kind": kind, "details": details.duplicate(true),
		"epoch_s": state.clock_s, "body": p.body, "altitude_m": p.altitude_m, "angle_rad": p.angle_rad,
		"sunlit": not light.shadow, "science_w": light.granted.science, "size_bytes": int(bytes),
		"remaining_bits": float(bytes) * 8.0, "status": "queued", "path": [],
		"sent_s": -1.0, "arrival_s": -1.0, "received_s": -1.0}
	node.queue.append(id)
	return {"ok": true, "reason": "", "id": id, "duplicate": false}


# No future light cycle can power a physically disabled sender. Skip the
# scheduling loop while it is disconnected and integrate the coast directly.
static func _eligible(node: Dictionary) -> bool:
	if node.queue.is_empty() or not node.radio.enabled or not node.radio.pointed or not node.loads.radio.enabled:
		return false
	if node.charge_j > 0.0:
		return true
	return Power.distribution(node, node.solar_w).radio >= node.loads.radio.watts


# Only the science instrument switch is exposed to scheduled uplinks.
# Delayed commands never steer the vessel or change inventory.
func _commands(now: float) -> void:
	for id in state.pending.duplicate():
		var cmd: Dictionary = state.commands[id]
		if cmd.status == "in_flight" and cmd.arrival_s <= now and cmd.arrival_s <= cmd.deadline_s:
			state.nodes[cmd.tag].loads.science.enabled = cmd.enabled
			cmd.status = "applied"
			state.pending.erase(id)
		elif now >= cmd.deadline_s:
			cmd.status = "expired"
			state.pending.erase(id)
		elif cmd.status == "queued":
			var link := Links.route(state, cmd.tag, now, 1024.0)
			if link.ok:
				cmd.path = link.path
				cmd.path.reverse()
				cmd.status = "in_flight"
				cmd.sent_s = now
				cmd.arrival_s = Links.reception(state, cmd.path, now + 1024.0 / link.rate_bps)


func _next(cursor: float, end: float) -> Dictionary:
	var stop := end
	var links := {}
	# Sample the forward side of exact eclipse and horizon boundaries. Avoid
	# choosing a zero-duration contact because of floating-point roundoff.
	var epsilon := maxf(1e-8, maxf(1.0, absf(cursor)) * 1.0e-15)
	var probe := minf(cursor + epsilon, 0.5 * (cursor + end))
	for id in state.pending:
		var cmd: Dictionary = state.commands[id]
		stop = minf(stop, cmd.deadline_s)
		if cmd.status == "in_flight":
			stop = minf(stop, cmd.arrival_s)
		else:
			var node: Dictionary = state.nodes[cmd.tag]
			if node.loads.radio.enabled and (node.charge_j > 0.0 or Power.distribution(node, node.solar_w).radio >= node.loads.radio.watts):
				var earliest := Links.possible_from(state, cmd.tag, cursor)
				if earliest <= probe:
					earliest = probe + Links.next_change(state, cmd.tag, probe, cursor)
				stop = minf(stop, earliest)
	for tag in state.nodes:
		var node: Dictionary = state.nodes[tag]
		if not _eligible(node):
			continue
		var earliest := Links.possible_from(state, tag, cursor)
		if earliest > probe:
			stop = minf(stop, earliest)
			continue
		var m: Dictionary = state.observations[node.queue.front()]
		var change := Links.next_change(state, tag, probe, cursor)
		stop = minf(stop, probe + change)
		var link := Links.route(state, tag, probe, m.remaining_bits)
		if link.ok:
			links[tag] = link
			stop = minf(stop, cursor + m.remaining_bits / link.rate_bps)
	if stop <= cursor:
		stop = minf(cursor + epsilon, end)
	return {"end": stop, "links": links}


func _send(node: Dictionary, link: Dictionary, start: float, finish: float) -> void:
	var message: Dictionary = state.observations[node.queue.front()]
	message.status = "sending"
	message.path = link.path
	var complete: float = start + message.remaining_bits / link.rate_bps
	if complete > finish:
		message.remaining_bits = maxf(0.0, message.remaining_bits - (finish - start) * link.rate_bps)
		return
	message.remaining_bits = 0.0
	message.sent_s = complete
	message.arrival_s = Links.reception(state, link.path, complete)
	message.status = "in_flight"
	node.queue.pop_front()
	state.in_flight.append(message.id)


func _receive(end: float) -> void:
	var incoming := []
	for id in state.in_flight:
		var m: Dictionary = state.observations[id]
		if m.arrival_s <= end:
			incoming.append(m)
	incoming.sort_custom(func(a, b): return a.arrival_s < b.arrival_s if a.arrival_s != b.arrival_s else a.id < b.id)
	for m in incoming:
		m.status = "received"
		m.received_s = m.arrival_s
		state.received.append(m.id)
		state.in_flight.erase(m.id)


func advance_to(epoch_s: float) -> bool:
	if not Values.nonnegative(epoch_s) or epoch_s < state.clock_s:
		return false
	var cursor: float = state.clock_s
	# Reject a non-representable energy ledger before committing the interval.
	for n in state.nodes.values():
		var scale := maxf(n.solar_w, Power.demand(n))
		if not is_finite(n.generated_j + n.consumed_j + (epoch_s - cursor) * scale):
			return false
	_commands(cursor)
	while cursor < epoch_s:
		var event := _next(cursor, epoch_s)
		var stop: float = event.end
		for tag in state.nodes:
			var n: Dictionary = state.nodes[tag]
			if event.links.has(tag):
				_send(n, event.links[tag], cursor, stop)
			elif not n.queue.is_empty():
				state.observations[n.queue.front()].status = "queued"
			Power.advance(n, cursor, stop)
		cursor = stop
		_commands(cursor)
	_receive(epoch_s)
	state.clock_s = epoch_s
	return true


func snapshot() -> Dictionary:
	return state.duplicate(true)


func restore(data: Variant, epoch_s: float) -> bool:
	if not Schema.valid(data, SCHEMA, epoch_s):
		return false
	state = data.duplicate(true)
	state.clock_s = epoch_s
	state.next_id = int(state.next_id)
	return true

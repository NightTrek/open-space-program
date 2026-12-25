extends RefCounted

const Power = preload("res://core/relay/power.gd")
const Paths = preload("res://core/routes/paths.gd")


static func number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value)


static func nonnegative(value: Variant) -> bool:
	return number(value) and value >= 0.0


static func integer(value: Variant) -> bool:
	return number(value) and int(value) == value


static func positive_integer(value: Variant) -> bool:
	return integer(value) and value > 0


static func _text(value: Variant) -> bool:
	return value is String and not value.is_empty()


static func metadata(value: Variant) -> bool:
	if value == null or value is bool or value is String or number(value):
		return true
	if value is Dictionary:
		for key in value:
			if not _text(key) or not metadata(value[key]):
				return false
		return true
	if value is Array:
		for item in value:
			if not metadata(item):
				return false
		return true
	return false


static func same(a: Variant, b: Variant) -> bool:
	if number(a):
		return number(b) and a == b
	if typeof(a) != typeof(b):
		return false
	if a is Dictionary or a is Array:
		if a.size() != b.size():
			return false
		for k in (a.keys() if a is Dictionary else range(a.size())):
			if (a is Dictionary and not b.has(k)) or not same(a[k], b[k]):
				return false
		return true
	return a == b


static func radio(r: Variant) -> bool:
	if not r is Dictionary or not _text(r.get("band")):
		return false
	for key in ["enabled", "pointed", "repeater"]:
		if not r.get(key) is bool:
			return false
	return nonnegative(r.get("range_m")) and number(r.get("rate_bps")) and r.rate_bps > 0


static func _track(segments: Variant, epoch: float) -> bool:
	if not segments is Array or segments.is_empty():
		return false
	for i in segments.size():
		var a: Variant = segments[i]
		if not a is Dictionary or not _text(a.get("primary")) or not Paths.BODIES.has(a.primary) or not a.get("arc") is Dictionary:
			return false
		for key in ["radius_m", "angle_rad", "omega", "start_s", "end_s"]:
			if not number(a.get(key)):
				return false
		if a.radius_m <= 0.0 or a.start_s < 0.0 or (i == 0 and a.start_s - epoch > 1e-7):
			return false
		if i > 0 and absf(segments[i - 1].end_s - a.start_s) > 1e-7:
			return false
		if i == segments.size() - 1:
			if a.end_s != -1.0 or not a.arc.is_empty():
				return false
		elif a.end_s <= a.start_s or a.arc.is_empty():
			return false
		if not a.arc.is_empty():
			var leg: Dictionary = a.arc
			if not _text(leg.get("primary")) or leg.primary != a.primary or not _text(leg.get("kind")):
				return false
			if leg.get("shape") not in ["ellipse", "hyperbola"]:
				return false
			for key in ["a_m", "e", "start_s", "end_s", "mean0_rad", "argument_rad"]:
				if not number(leg.get(key)):
					return false
			if leg.a_m != a.radius_m or leg.end_s != a.end_s or leg.start_s != a.start_s:
				return false
			if leg.e < 0.0 or leg.e == 1.0 or (leg.e > 1.0) != (leg.shape == "hyperbola"):
				return false
			if leg.a_m * absf(leg.e - 1.0) < Paths.BODIES[a.primary].radius_m:
				return false
		if a.has("contacts"):
			if not a.contacts is Array or a.arc.is_empty():
				return false
			var last: float = a.start_s
			for edge in a.contacts:
				if not number(edge) or edge <= last or edge > a.end_s:
					return false
				last = edge
	return true


static func loads(devices: Variant) -> bool:
	if not devices is Dictionary or devices.size() != Power.LOADS.size():
		return false
	for key in Power.LOADS:
		var device: Variant = devices.get(key)
		if not device is Dictionary or not device.get("enabled") is bool or not integer(device.get("priority")):
			return false
		if not nonnegative(device.get("watts")):
			return false
	return is_finite(Power.demand({"loads": devices}))


static func _node(node: Variant, epoch: float, hub: bool) -> bool:
	if not node is Dictionary or not _track(node.get("track"), epoch) or not radio(node.get("radio")):
		return false
	if hub:
		return not node.has("loads") and not node.has("queue")
	if not loads(node.get("loads")) or not node.get("queue") is Array:
		return false
	for k in ["capacity_j", "charge_j", "solar_w", "initial_j", "generated_j", "consumed_j",
			"curtailed_j", "unserved_j", "removed_j"]:
		if not nonnegative(node.get(k)):
			return false
	if node.charge_j > node.capacity_j:
		return false
	if not nonnegative(node.get("shore_j", 0.0)):
		return false
	var produced: float = node.initial_j + node.generated_j + node.get("shore_j", 0.0)
	var used: float = node.charge_j + node.consumed_j + node.curtailed_j + node.removed_j
	return is_finite(used) and is_finite(produced) \
		and absf(produced - used) <= 1e-6 + produced * 1e-12


static func _path(data: Dictionary, path: Array, source: String, destination: String) -> bool:
	if path.size() < 2:
		return false
	var visited := {}
	for vertex in path:
		if not _text(vertex) or visited.has(vertex) or not (data.nodes.has(vertex) or data.hubs.has(vertex)):
			return false
		visited[vertex] = true
	return path.front() == source and path.back() == destination


static func _record(data: Dictionary, id: String, mail: Variant) -> bool:
	if not mail is Dictionary or not _text(mail.get("id")) or mail.id != id:
		return false
	if not _text(mail.get("tag")) or not data.nodes.has(mail.tag) or not _text(mail.get("kind")):
		return false
	if not mail.get("details") is Dictionary or not metadata(mail.details) or not mail.get("path") is Array:
		return false
	if not _text(mail.get("body")) or not Paths.BODIES.has(mail.body) or not mail.get("sunlit") is bool:
		return false
	for k in ["epoch_s", "sent_s", "arrival_s", "received_s", "altitude_m", "angle_rad", "science_w", "remaining_bits"]:
		if not number(mail.get(k)):
			return false
	if mail.epoch_s < 0.0 or mail.epoch_s > data.clock_s or mail.science_w < 0:
		return false
	if not positive_integer(mail.get("size_bytes")) or mail.remaining_bits > 8.0 * mail.size_bytes:
		return false
	if not positive_integer(mail.details.get("size_bytes", mail.size_bytes)) or mail.details.get("size_bytes", mail.size_bytes) != mail.size_bytes:
		return false
	if not mail.path.is_empty() and not _path(data, mail.path, mail.tag, "cairn"):
		return false
	if mail.get("status") in ["queued", "sending"]:
		if mail.status == "sending" and mail.path.is_empty():
			return false
		return mail.remaining_bits > 0.0 and mail.sent_s == -1.0 and mail.arrival_s == -1.0 and mail.received_s == -1.0
	if mail.path.is_empty() or mail.remaining_bits != 0.0 or mail.sent_s < mail.epoch_s or mail.sent_s > data.clock_s:
		return false
	if mail.arrival_s < mail.sent_s:
		return false
	if mail.get("status") == "in_flight":
		return mail.arrival_s > data.clock_s and mail.received_s == -1.0
	return mail.get("status") == "received" and mail.received_s == mail.arrival_s and mail.received_s <= data.clock_s


static func valid(data: Variant, schema: String, epoch: float) -> bool:
	if not data is Dictionary or not _text(data.get("schema")) or data.schema != schema:
		return false
	if not nonnegative(data.get("clock_s")) or not nonnegative(epoch) or absf(data.clock_s - epoch) > 1e-7:
		return false
	if not data.get("light_delay") is bool or not positive_integer(data.get("next_id")):
		return false
	for key in ["nodes", "observations", "hubs", "commands"]:
		if not data.get(key) is Dictionary:
			return false
	if not _commands(data):
		return false
	if data.hubs.size() != 2 or not data.hubs.has_all(["cairn", "loom"]):
		return false
	for id in data.hubs:
		if not _node(data.hubs[id], epoch, true):
			return false
	var assigned := {}
	for tag in data.nodes:
		if not _text(tag) or data.hubs.has(tag) or not _node(data.nodes[tag], epoch, false):
			return false
		for id in data.nodes[tag].queue:
			if not _text(id) or assigned.has(id):
				return false
			assigned[id] = ["node", tag]
	for key in ["in_flight", "received"]:
		if not data.get(key) is Array:
			return false
		for id in data[key]:
			if not _text(id) or assigned.has(id):
				return false
			assigned[id] = ["system", key]
	if assigned.size() != data.observations.size():
		return false
	for id in data.observations:
		var mail: Variant = data.observations[id]
		if not _text(id) or not assigned.has(id) or not _record(data, id, mail):
			return false
		var queue := ["node", mail.tag] if mail.status in ["queued", "sending"] else ["system", mail.status]
		if assigned[id] != queue:
			return false
	return true


static func _commands(data: Dictionary) -> bool:
	if not data.get("pending") is Array:
		return false
	var pending := {}
	for id in data.pending:
		if not _text(id) or pending.has(id) or not data.commands.has(id):
			return false
		pending[id] = true
	for id in data.commands:
		var c: Variant = data.commands[id]
		if not _text(id) or not c is Dictionary or not c.get("enabled") is bool:
			return false
		if not _text(c.get("tag")) or not data.nodes.has(c.tag) or not c.get("path") is Array:
			return false
		if c.get("status") not in ["queued", "in_flight", "expired", "applied"]:
			return false
		for k in ["issued_s", "deadline_s", "sent_s", "arrival_s"]:
			if not number(c.get(k)):
				return false
		if c.issued_s < 0 or c.issued_s > data.clock_s or c.deadline_s <= c.issued_s:
			return false
		if pending.has(id) != (c.status in ["queued", "in_flight"]):
			return false
		if pending.has(id) != (c.deadline_s > data.clock_s and c.status != "applied"):
			return false
		if c.status == "queued" or (c.status == "expired" and c.sent_s == -1.0):
			if c.sent_s != -1.0 or c.arrival_s != -1.0 or not c.path.is_empty():
				return false
			continue
		if c.sent_s < c.issued_s or c.sent_s > data.clock_s or c.arrival_s < c.sent_s:
			return false
		if not _path(data, c.path, "cairn", c.tag):
			return false
		if c.status == "in_flight" and c.arrival_s <= data.clock_s:
			return false
		if c.status == "applied" and c.arrival_s > minf(c.deadline_s, data.clock_s):
			return false
	return true

extends RefCounted
## Validate detached snapshots before the host replaces a live crew.
const Catalog = preload("res://core/crew/catalog.gd")
const ACTIONS := ["board", "disembark", "eva", "pilot", "relieve", "take", "stow",
	"open", "close", "monitor", "refill", "reserve", "distress", "rescue", "assist",
	"transfer", "complete", "cancel", "field", "return", "rover", "walk", "launch", "land"]


static func _number(x: Variant) -> bool:
	return (x is int or x is float) and is_finite(x)


static func _positive(x: Variant) -> bool:
	return _number(x) and x >= 0.0


static func _count(x: Variant) -> bool:
	return _positive(x) and int(x) == x


static func _tag(v: Variant) -> bool:
	return v is String and not v.is_empty() and not v.begins_with("eva/") and not v.begins_with("field/")


static func _vector(v: Variant) -> bool:
	return v is Array and v.size() == 3 and _number(v[0]) and _number(v[1]) and _number(v[2])


static func _pose(d: Dictionary) -> bool:
	return d.get("frame") is String and _vector(d.get("position_m")) and _vector(d.get("velocity_mps"))


static func _field(d: Dictionary) -> bool:
	if not _pose(d) or not d.get("kind") is String or d.kind != "field" or d.get("mode") not in ["eva", "rover"]:
		return false
	return _positive(d.get("sample_kg")) and _positive(d.get("walk_m")) and _positive(d.get("drive_m"))


static func valid_context(state: Dictionary, context: Dictionary) -> bool:
	if not _positive(context.get("clock_s")) or not context.get("vessels") is Dictionary:
		return false
	var bays: Dictionary = context.vessels
	for tag in bays:
		var b = bays[tag]
		if not _tag(tag) or not b is Dictionary or not b.get("name") is String:
			return false
		if b.get("kind") not in ["base", "ship", "station", "aircraft"] or not b.get("port") is String or not b.get("phase") is String:
			return false
		if not _positive(b.get("flight_s", 0.0)) or not b.get("active", false) is bool or not b.get("flight_active", false) is bool:
			return false
		if not b.get("linked", []) is Array or not b.get("hatch_open", true) is bool or not b.get("pressurized", true) is bool:
			return false
		if not b.get("field", {}) is Dictionary or not (b.get("field", {}).is_empty() or _field(b.field)):
			return false
		if b.has("position_m") or b.has("velocity_mps"):
			if not _pose(b):
				return false
	for person in state.people.values():
		if not bays.has(person.bay):
			return false
	for item in state.gear.values():
		if item.holder == "" and not bays.has(item.bay):
			return false
	for tag in state.closed:
		if not bays.has(tag):
			return false
	for ticket in state.pending.values():
		if not bays.has(ticket.target):
			return false
	return true


static func _template(value: Variant, expected: Dictionary) -> bool:
	if not value is Dictionary:
		return false
	for key in expected:
		if expected[key] is String and not value.get(key) is String:
			return false
		if _number(expected[key]) and not _number(value.get(key)):
			return false
		if not value.has(key) or value[key] != expected[key]:
			return false
	return true


static func _actor(a: Variant, profile: Dictionary, clock_s: float) -> bool:
	if not _template(a, profile) or not _tag(a.get("bay")):
		return false
	if not a.get("active") is bool or not a.get("pilot") is bool or not a.get("distress") is bool:
		return false
	if not a.get("outside") is Dictionary or not a.get("supply") is Dictionary:
		return false
	if not a.get("last_port") is String or not a.get("took_off") is bool:
		return false
	if not a.get("phase") is String or not _positive(a.get("meter_s")):
		return false
	if not _count(a.get("flights")) or not _count(a.get("rescues")):
		return false
	for key in ["flight_s", "pilot_s", "eva_s"]:
		if not _positive(a.get(key)) or a[key] > clock_s + 1e-6:
			return false
	if a.pilot_s > a.flight_s + 1e-6:
		return false
	for key in Catalog.SUPPLY:
		if not _positive(a.supply.get(key)) or a.supply[key] > Catalog.SUPPLY[key]:
			return false
	if a.outside.is_empty():
		return true
	if not a.outside.get("kind") is String or not a.outside.get("mode") is String:
		return false
	if a.outside.kind == "field":
		return a.pilot and _field(a.outside)
	return not a.pilot and a.outside.get("kind") == "tether" and a.outside.get("mode") == "eva" and _pose(a.outside)


static func _reservation(ticket: Variant, id: String, data: Dictionary) -> bool:
	if not ticket is Dictionary or not data.people.has(id):
		return false
	var actor: Dictionary = data.people[id]
	if not actor.outside.is_empty() or not _tag(ticket.get("source")) or actor.bay != ticket.source:
		return false
	if not _tag(ticket.get("target")) or ticket.source == ticket.target:
		return false
	if not _positive(ticket.get("reserved_s")) or ticket.reserved_s > data.clock_s:
		return false
	return ticket.get("seat") is String and ticket.seat == ticket.target + "/seat/" + id


# Review every custody change in sequence. Reordering dictionary keys cannot
# change ownership. Reordering an event or editing a final owner is detectable.
static func _history(data: Dictionary) -> bool:
	var model := Catalog.initial()
	var when := 0.0
	for i in data.log.size():
		var e = data.log[i]
		if not e is Dictionary or not _count(e.get("seq")) or e.seq != i + 1:
			return false
		if not _positive(e.get("time")) or e.time < when or e.time > data.clock_s:
			return false
		for field in ["person", "source", "target", "action", "item", "detail"]:
			if not e.get(field) is String:
				return false
		if not model.people.has(e.person) or e.action not in ACTIONS:
			return false
		var p: Dictionary = model.people[e.person]
		var ticket = model.pending.get(e.person)
		match e.action:
			"take", "stow":
				if not model.gear.has(e.item):
					return false
				var g: Dictionary = model.gear[e.item]
				if e.action == "take":
					if g.bay != p.bay or e.source != g.bay or e.target != e.person:
						return false
					g.holder = e.person
					g.bay = ""
				else:
					if g.holder != e.person or e.source != e.person or e.target != p.bay:
						return false
					g.bay = p.bay
					g.holder = ""
			"close", "open":
				if e.action == "close":
					model.closed[e.target] = true
				else:
					model.closed.erase(e.target)
			"pilot", "relieve": p.pilot = e.action == "pilot"
			"distress": p.distress = true
			"assist":
				if not model.people.has(e.detail) or e.detail == e.person:
					return false
				p.rescues += 1
			"launch": p.flights += 1
			"monitor": model.monitor = not model.monitor
			"transfer":
				if ticket or p.bay != e.source or e.target == e.source:
					return false
				model.pending[e.person] = {"source": e.source, "target": e.target,
					"reserved_s": e.time, "seat": e.target + "/seat/" + e.person}
			"cancel":
				if not ticket or ticket.source != e.source or ticket.target != e.target:
					return false
				model.pending.erase(e.person)
			"eva", "field":
				if e.source != p.bay or not p.outside.is_empty():
					return false
				p.outside.kind = "field" if e.action == "field" else "tether"
				p.pilot = e.action == "field"
			"return":
				if p.outside.get("kind") != "field" or e.target != p.bay:
					return false
				p.outside = {}
			"board", "complete", "rescue", "disembark":
				if e.action == "complete":
					if not ticket or ticket.source != e.source or ticket.target != e.target:
						return false
					model.pending.erase(e.person)
				var source: String = p.bay if p.outside.is_empty() else "eva/" + e.person
				if source != e.source or source == e.target:
					return false
				p.bay = e.target
				p.outside = {}
				p.pilot = false
				p.distress = false
		when = e.time
	for id in model.people:
		for key in ["bay", "pilot", "distress", "rescues", "flights"]:
			if model.people[id][key] != data.people[id][key]:
				return false
		if model.people[id].outside.get("kind") != data.people[id].outside.get("kind"):
			return false
	return model.gear == data.gear and model.pending == data.pending and model.closed == data.closed and model.monitor == data.monitor


static func _anchored(outside: Dictionary, bay: Dictionary) -> bool:
	if outside.frame != bay.get("frame", "local"):
		return false
	for key in ["position_m", "velocity_mps"]:
		var reading: Array = bay.get(key, [0.0, 0.0, 0.0])
		for i in 3:
			# Allow JSON roundoff at interplanetary distances.
			if absf(outside[key][i] - reading[i]) > maxf(1e-5, absf(reading[i]) * 1e-13):
				return false
	return true


static func valid(data: Variant, context := {}) -> bool:
	if not data is Dictionary or not data.get("schema") is String or data.schema != Catalog.SCHEMA:
		return false
	for field in ["people", "gear", "closed", "pending"]:
		if not data.get(field) is Dictionary:
			return false
	if not data.get("log") is Array or not _positive(data.get("clock_s")) or not data.get("monitor") is bool:
		return false
	if not _count(data.get("revision")) or data.revision != data.log.size():
		return false
	if data.people.size() != Catalog.PROFILES.size() or data.gear.size() != Catalog.STORES.size():
		return false
	var pilots := {}
	for id in Catalog.PROFILES:
		if not _actor(data.people.get(id), Catalog.PROFILES[id], data.clock_s):
			return false
		var actor: Dictionary = data.people[id]
		if actor.pilot:
			if pilots.has(actor.bay):
				return false
			pilots[actor.bay] = id
	for id in Catalog.STORES:
		var item = data.gear.get(id)
		if not _template(item, Catalog.STORES[id]) or not item.get("bay") is String or not item.get("holder") is String:
			return false
		if item.holder.is_empty():
			if not _tag(item.bay):
				return false
		elif not item.bay.is_empty() or not data.people.has(item.holder):
			return false
	for tag in data.closed:
		if not _tag(tag) or not data.closed[tag] is bool or not data.closed[tag]:
			return false
	for id in data.pending:
		if not id is String or not _reservation(data.pending[id], id, data):
			return false
	if not _history(data):
		return false
	if not context.is_empty():
		if not valid_context(data, context) or absf(data.clock_s - context.clock_s) > 1e-6:
			return false
		for actor in data.people.values():
			var bay: Dictionary = context.vessels[actor.bay]
			if actor.outside.get("kind") == "tether" and not _anchored(actor.outside, bay):
				return false
			if actor.pilot and (bay.kind not in ["ship", "aircraft"] or actor.outside != bay.get("field", {})):
				return false
	return true

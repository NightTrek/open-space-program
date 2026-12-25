extends RefCounted
## An open approach must be present in both launch logs and in a compact
## session. Reading either side in isolation could silently drop a joint.
const Formation = preload("res://core/flightline/formation.gd")
const Records = preload("res://core/flightline/records.gd")
const Flight = Formation.Flight
const Pair = Formation.Pair
const EVENTS := ["Guide", "Hold", "Brake", "Manual", "Retreat", "Locked", "Rebounded", "Released", "Missed"]


static func _start(flight: Flight) -> float:
	for i in range(flight.events.size() - 1, -1, -1):
		var event: Dictionary = flight.events[i]
		if event.kind.begins_with(Formation.PREFIX) and (event.kind.ends_with(Formation.OPEN) \
				or event.kind.ends_with(Formation.INITIAL)):
			return event.time
	return -1.0


static func read(raw: Variant, by_id: Dictionary) -> Formation:
	if not raw is Dictionary or raw.size() != 3 or not raw.get("session") is Dictionary:
		return null
	for field in ["primary_id", "target_id"]:
		if not Records.index_valid(raw.get(field)) or not by_id.has(int(raw[field])):
			return null
	if raw.primary_id == raw.target_id:
		return null
	var a: Flight = by_id[int(raw.primary_id)]
	var b: Flight = by_id[int(raw.target_id)]
	var link := Formation.new(a, b, Pair.new())
	return link if link.resume(raw.session, _start(a), _start(b)) else null


static func _ids(label: String) -> Array:
	var numbers := label.split(" → ")
	if numbers.size() != 2:
		return []
	var ids := []
	for text in numbers:
		if not text.is_valid_int() or text.length() > 19 or (text.length() == 19 and text > "9223372036854775807"):
			return []
		var id := text.to_int()
		if id <= 0 or str(id) != text:
			return []
		ids.append(id)
	return ids if ids[0] != ids[1] else []


static func _matches(events: Array, flight: Flight, link: Formation) -> bool:
	var session := link.pair.snapshot(false)
	var expected: Array = session.program.events
	if events.size() != expected.size():
		return false
	for i in events.size():
		var at: float = expected[i].time_s
		if flight == link.receiver:
			at = link.receiver_age(at)
		if events[i].kind != expected[i].kind or events[i].time != at:
			return false
	# Manual inputs need not change mode. They can clear the outcome text
	# after a miss or release while the flight is already under manual control.
	var last: String = events.back().kind if events else "Manual"
	if last in ["Released", "Missed", "Rebounded"]:
		return session.program.mode == "manual" and session.program.status in [last, "Manual"]
	return session.program.mode == last.to_lower() and session.program.status == last


static func consistent(flight: Flight, link: Formation, modern: bool) -> bool:
	var ids := []
	var events := []
	var locked := false
	var needs_origin: bool = flight.events[0].kind == "In formation"
	for i in flight.events.size():
		var event: Dictionary = flight.events[i]
		if not event.kind.begins_with(Formation.PREFIX):
			if event.kind == "In formation" and (i != 0 or not modern):
				return false
			continue
		if not modern or event.body != 0:
			return false
		var fields: PackedStringArray = event.kind.trim_prefix(Formation.PREFIX).split("  /  ")
		if fields.size() != 2:
			return false
		var kind := fields[1]
		if kind in [Formation.OPEN, Formation.INITIAL]:
			if ids or needs_origin != (kind == Formation.INITIAL) or (needs_origin and event.time != 0.0):
				return false
			ids = _ids(fields[0])
			if flight.id not in ids:
				return false
			needs_origin = false
			continue
		if not ids or event.kind != Formation.label(ids[0], ids[1], kind):
			return false
		if kind == Formation.CLOSE:
			if locked:
				return false
			ids = []
			events = []
			continue
		if kind not in EVENTS or locked != (kind == "Released"):
			return false
		locked = kind == "Locked"
		events.append({"kind": kind, "time": event.time})
	if needs_origin:
		return false
	if not link:
		return ids.is_empty()
	return ids == link.ids() and locked == link.locked and _matches(events, flight, link)


static func _trace(flight: Flight, index: Dictionary, logs: Dictionary) -> bool:
	var locked := false
	var shared := []
	for row in flight.events:
		if not row.kind.begins_with(Formation.PREFIX):
			if locked and row.body == 0 and row.kind.begins_with(Flight.Reference.PREFIX):
				shared.append(row)
			continue
		# consistent() already checked both IDs and transitions.
		var fields: PackedStringArray = row.kind.trim_prefix(Formation.PREFIX).split("  /  ")
		var action := fields[1]
		if action in [Formation.INITIAL, Formation.OPEN]:
			var ids := _ids(fields[0])
			if not index.has(ids[0]) or not index.has(ids[1]):
				shared = []
				continue
			var a: Flight = index[ids[0]]
			var b: Flight = index[ids[1]]
			if a.trial_mu != b.trial_mu or (action == Formation.INITIAL and a.epoch_s != b.epoch_s):
				return false
			if not logs.has(fields[0]):
				logs[fields[0]] = [[], []]
			shared = logs[fields[0]][ids.find(flight.id)]
		if action == "Locked":
			locked = true
		elif action == "Released":
			locked = false
		shared.append(row)
	return true


# Paired controls and each field change under lock are one event observed
# from two clocks. Independent crossings before capture can differ. The
# partner may have been retired after release, so audit surviving pairs.
static func paired_history(index: Dictionary) -> bool:
	var logs := {}
	for flight in index.values():
		if not _trace(flight, index, logs):
			return false
	for pair in logs.values():
		var lead: Array = pair[0]
		var receiver: Array = pair[1]
		if lead.size() != receiver.size():
			return false
		var offset := 0.0
		var start := 0.0
		for i in lead.size():
			var event: Dictionary = lead[i]
			if event.kind != receiver[i].kind:
				return false
			if event.kind.ends_with(Formation.INITIAL) or event.kind.ends_with(Formation.OPEN):
				start = receiver[i].time
				offset = start - event.time
			elif receiver[i].time != maxf(start, event.time + offset):
				return false
	return true

extends RefCounted
## Validate the saved program in isolation. Unarmed drafts remain editable
## after a coast, but a live burn belongs to its exact vehicle and time.
const Craft = preload("res://core/rigid/craft.gd")
const F = Craft.F
const Schedule = preload("res://core/maneuvers/schedule.gd")
const Pilot = preload("res://core/maneuvers/pilot.gd")
const Impulse = preload("res://core/maneuvers/impulse.gd")
const SCHEMA := "vela-maneuvers/1"
const OUTCOMES := ["Maneuver complete", "Interrupted", "Pointing error", "No usable thrust"]
const STATUS := ["Armed", "Coasting", "Turning", "Firing"]


static func stamp(s: Dictionary) -> Dictionary:
	var result := Impulse.anchor(s)
	result.partial_tick = s.partial_tick
	result.controls = s.controls.duplicate()
	result.wheel_nms = s.wheel_nms.duplicate()
	return result


static func _reading(row: Variant, previous: float, endpoint: float) -> bool:
	if not row is Dictionary or row.size() != 13 or not row.get("id") is String:
		return false
	if not row.get("outcome") is String or row.outcome not in OUTCOMES:
		return false
	for field in ["epoch_s", "ended_s", "goal_mps", "achieved_mps", "spent_mps", "left_mps", "error_rad", "used_kg"]:
		if not F.number(row.get(field)) or row[field] < 0:
			return false
	if not F.number(row.get("started_s")) or row.ended_s < previous or row.ended_s > endpoint:
		return false
	if row.started_s != -1.0 and (row.started_s < previous or row.started_s > row.ended_s or row.started_s < row.epoch_s - 1e-10):
		return false
	if not F.valid(row.get("delta_mps")) or not F.valid(row.get("target_mps")):
		return false
	if row.outcome == OUTCOMES[0] and row.left_mps > Pilot.ACCURACY_MPS:
		return false
	return row.goal_mps == F.norm(row.target_mps) and row.achieved_mps == F.norm(row.delta_mps) \
		and row.left_mps == F.norm(F.add(row.target_mps, row.delta_mps, -1.0)) \
		and row.spent_mps + 1e-10 * maxf(1.0, row.spent_mps) >= row.achieved_mps


static func _anchor(sample: Dictionary, s: Dictionary) -> bool:
	if sample.size() != 9 or not F.whole(sample.get("tick")) or sample.tick > s.tick or sample.tick < 0:
		return false
	if s.tick - sample.tick > Pilot.ticks(s.hz):
		return false
	for field in ["p", "v", "center", "w"]:
		if not F.valid(sample.get(field)):
			return false
	for field in ["burned_kg", "impulse_ns"]:
		if not F.number(sample.get(field)) or sample[field] > s[field] or sample[field] < 0.0:
			return false
	if not F.number(sample.get("mass_kg")) or sample.mass_kg <= 0.0:
		return false
	if absf(sample.mass_kg + sample.burned_kg - s.mass_kg - s.burned_kg) > 1e-9 * s.mass_kg:
		return false
	return F.valid(sample.get("q"), 4) and absf(F.dot(sample.q, sample.q) + sample.q[3] * sample.q[3] - 1.0) < 1e-8


static func _controller(r: Dictionary, node: Dictionary, s: Dictionary, status: String) -> bool:
	if r.size() != 12 or not r.get("id") is String or r.id != node.id or status not in STATUS:
		return false
	if not r.get("phase") is String or r.phase not in ["waiting", "slewing", "burning"]:
		return false
	for field in ["tick", "hz", "next_tick"]:
		if not F.whole(r.get(field)):
			return false
	if r.tick != s.tick or r.hz != s.hz or r.next_tick < s.tick or r.get("stamp") != stamp(s):
		return false
	for field in ["started_s", "spent_mps", "used_kg"]:
		if not F.number(r.get(field)):
			return false
	if r.spent_mps < 0.0 or r.used_kg < 0.0 or r.used_kg > s.burned_kg + 1e-10:
		return false
	if not F.valid(r.get("achieved")) or F.norm(r.achieved) > r.spent_mps + maxf(1.0, r.spent_mps) * 1e-10:
		return false
	if not r.get("goal") is Array or not r.get("reference") is Dictionary:
		return false
	var trigger := ceili(node.epoch_s * float(s.hz))
	if r.phase != "burning":
		if r.reference or r.spent_mps != 0.0 or r.used_kg != 0.0 or r.started_s != -1:
			return false
		if r.next_tick > maxi(trigger, int(s.tick)):
			return false
	else:
		if not _anchor(r.reference, s) or s.tick < trigger or r.next_tick - r.reference.tick > Pilot.ticks(s.hz):
			return false
		if r.started_s != -1 and (r.started_s < node.epoch_s - 1e-10 or r.started_s > s.elapsed_s):
			return false
	if r.phase == "waiting":
		return r.goal.is_empty() and status in ["Armed", "Coasting"]
	var speed := F.norm([node.forward_mps, node.outward_mps, node.normal_mps])
	return F.valid(r.goal) and absf(F.norm(r.goal) - speed) <= maxf(1.0, speed) * 1e-10


static func valid(data: Variant, s: Dictionary) -> bool:
	if not data is Dictionary or data.size() != 7 or not data.get("schema") is String or data.schema != SCHEMA:
		return false
	if not data.get("run") is Dictionary or not data.get("status") is String or not data.get("history") is Array:
		return false
	if not data.get("previous") is Array or not F.whole(data.get("next")) or data.next <= 0:
		return false
	var hz: int = s.hz
	var next: int = data.next
	if not data.get("nodes") is Array:
		return false
	var completed := {}
	var epoch := 0.0
	for entry in data.history:
		if not _reading(entry, epoch, s.elapsed_s) or completed.has(entry.id):
			return false
		var number := Schedule.sequence(entry.id)
		if number <= 0 or number >= next:
			return false
		completed[entry.id] = true
		epoch = entry.ended_s
	var pending: Array = data.nodes
	if data.run:
		if not pending or not Schedule.ordered([pending.front()], hz, next):
			return false
		if not _controller(data.run, pending[0], s, data.status):
			return false
		if data.run.started_s >= 0.0:
			if completed.has(pending[0].id):
				return false
			completed[pending[0].id] = true
			pending = pending.slice(1)
	for plan in data.previous + [pending]:
		if not Schedule.ordered(plan, hz, next):
			return false
		for row in plan:
			if completed.has(row.id):
				return false
	if data.run.is_empty():
		return data.status in OUTCOMES or data.status in ["Manual", "Draft"]
	return true


static func matches_trace(history: Array, run: Dictionary, next_id: int, events: Array) -> bool:
	# A failed attempt can leave an unfired node in the draft. Every actual
	# ignition and final outcome must agree with the primary's event trace.
	var expected := []
	for row in history:
		if row.started_s >= 0.0:
			expected.append(["Ignition  /  " + row.id, row.started_s])
		expected.append([row.outcome + "  /  " + row.id, row.ended_s])
	if run and run.started_s >= 0.0:
		expected.append(["Ignition  /  " + run.id, run.started_s])
	var index := 0
	var armed := false
	for event in events:
		if event.kind == "Maneuvers armed":
			if event.body != 0:
				return false
			armed = true
		if not event.kind.contains("  /  node-"):
			continue
		if event.body != 0 or not armed:
			return false
		if index < expected.size() and expected[index] == [event.kind, event.time]:
			index += 1
		else:
			if not event.kind.begins_with("No usable thrust  /  "):
				return false
			var id := Schedule.sequence(event.kind.trim_prefix("No usable thrust  /  "))
			if id <= 0 or id >= next_id:
				return false
	return index == expected.size() and (armed or (not run and not history))

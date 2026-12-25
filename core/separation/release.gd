extends RefCounted
## Active graph is derived from the immutable launch revision and the release
## journal. A paired release reserves all selected masses before separating.

const Assembly = preload("res://core/structures/assembly.gd")
const Stock = preload("res://core/yard/catalogue.gd")
const Split = preload("res://core/separation/split.gd")
const Recovery = preload("res://core/separation/recovery.gd")
const STAGE := "stage"
const ACTIONS := ["release", "release_group", STAGE]
const QUEUE := {"queue_kit": "release", "queue_group": "release_group", "queue_stage": STAGE}


static func setup(s: Dictionary) -> void:
	s.fragments = []
	s.release_queue = []
	s.fragment_epoch_s = 0.0
	s.recovery_armed = true
	s.spin_rad_s = 0.0
	s.stabilized = false
	s.eject_mps = 3.0 if s.design.get("schema") in [Assembly.SCHEMA] else 0.0


static func compatible(d: Dictionary) -> bool:
	var graph: bool = d.get("schema") in [Assembly.SCHEMA]
	var seen := {}
	var groups := {}
	for stage in d.stages:
		if not graph:
			if stage.has("attachments"):
				return false
			continue
		if not Stock.TANKS.has(stage.get("tank_id")) or not Stock.ENGINES.has(stage.get("engine_id")):
			return false
		if not Assembly.whole(stage.get("serial")) or not Assembly.valid_stage(stage, seen, groups):
			return false
	return true


# Flight also accepts custom point-mass stages with no physical parts.
# Only a fully specified hardware stack has centres and moments of inertia.
static func articulated(d: Dictionary) -> bool:
	if d.get("schema") not in [Assembly.SCHEMA, "yard/1"]:
		return false
	for stage in d.stages:
		if not Stock.TANKS.has(stage.get("tank_id")) or not Stock.ENGINES.has(stage.get("engine_id")):
			return false
	return true


static func effective(s: Dictionary, index: int) -> Dictionary:
	if index < 0 or index >= s.design.stages.size():
		return {}
	var origin: Dictionary = s.design.stages[index]
	if not origin.has("attachments") or s.get("fragments", []).is_empty():
		return origin
	var omitted := {}
	for f in s.fragments:
		if f.stage_index == index and f.kit_id:
			omitted[int(f.kit_id)] = true
	if omitted.is_empty():
		return origin
	var variant := origin.duplicate(true)
	variant.attachments = variant.attachments.filter(func(p): return not omitted.has(int(p.id)))
	return Assembly.resolve(variant)


static func targets(s: Dictionary, index: int, used := {}) -> Array:
	var stage := effective(s, index)
	if stage.is_empty():
		return []
	var fuel: float = s.stage_fuel_kg if index == s.stage else stage.fuel_kg
	var fraction: float = fuel / float(stage.fuel_kg) if stage.fuel_kg else 0.0
	var result := []
	var counts := {}
	for p in Assembly.parts(stage):
		if used.has(p.id):
			continue
		counts[p.link] = counts.get(p.link, 0) + 1
		result.append({"id": p.id, "group": p.link, "name": p.name, "part_id": p.part_id,
			"dry_kg": p.dry_kg, "fuel_kg": p.fuel_kg * fraction, "thrust_n": p.thrust_n,
			"socket": p.socket, "angle_rad": p.angle_rad})
	for part in result:
		if counts[part.group] == 1:
			part.group = 0
	return result


static func request(s: Dictionary, action: String, value: float, index: int, used := {}) -> Dictionary:
	if index < s.stage or index >= s.design.stages.size():
		return {}
	if action == STAGE:
		return {"stage": index, "action": action, "id": 0, "name": "Stage %02d" % (index + 1),
			"ids": []}
	if action not in ACTIONS or not Assembly.whole(value) or value <= 0:
		return {}
	var parts := targets(s, index, used)
	for p in parts:
		if p.id != value:
			continue
		var ids := [p.id]
		var label: String = "%s #%d" % [p.name, p.id]
		if action == "release_group":
			if p.group == 0:
				return {}
			ids.clear()
			for buddy in parts:
				if p.group == buddy.group:
					ids.append(buddy.id)
			label = "%d × %s" % [ids.size(), p.name]
		return {"stage": index, "action": action, "id": p.id, "name": label, "ids": ids}
	return {}


static func pending(s: Dictionary) -> Dictionary:
	var used := {}
	var index := int(s.stage)
	for item in s.release_queue:
		if item.action == STAGE:
			index += 1
		else:
			for id in item.ids:
				used[int(id)] = true
	return {"stage": index, "used": used}


static func enqueue(s: Dictionary, key: String, value: float) -> bool:
	var cursor := pending(s)
	var entry := request(s, QUEUE[key], value, cursor.stage, cursor.used)
	if entry.is_empty():
		return false
	s.release_queue.append(entry)
	return true


# Preserve unrelated instructions. In particular a partly spent linked group
# must never fall back to a different singleton during sequence playback.
static func prune(s: Dictionary) -> void:
	var keep := []
	var index := int(s.stage)
	var used := {}
	for item in s.release_queue:
		if index != item.stage:
			continue
		var entry := request(s, item.action, item.id, index, used)
		if entry.is_empty() or entry.ids != item.ids:
			continue
		keep.append(entry)
		if entry.action == STAGE:
			index += 1
		else:
			for id in entry.ids:
				used[id] = true
	s.release_queue = keep


static func _sequence(s: Dictionary) -> bool:
	var queue := []
	var index := int(s.stage)
	var used := {}
	for item in s.release_queue:
		if not item is Dictionary or not Assembly.whole(item.get("stage")) or item.stage != index:
			return false
		if not Assembly.whole(item.get("id")) or item.get("action") not in ACTIONS:
			return false
		var entry := request(s, item.action, item.id, index, used)
		if entry.is_empty() or entry.id != item.id or not item.get("ids") is Array:
			return false
		if entry.ids.size() != item.ids.size() or not item.get("name") is String or item.name != entry.name:
			return false
		for i in item.ids.size():
			if not Assembly.whole(item.ids[i]) or item.ids[i] != entry.ids[i]:
				return false
			used[entry.ids[i]] = true
		queue.append(entry)
		if entry.action == STAGE:
			index += 1
	s.release_queue = queue
	return true


static func restore(s: Dictionary, hz: int) -> bool:
	if not s.has("fragments"):
		for key in ["release_queue", "fragment_epoch_s", "spin_rad_s", "eject_mps", "recovery_armed"]:
			if s.has(key):
				return false
		setup(s)
	if not s.get("stabilized") is bool:
		return false
	if not s.fragments is Array or not s.get("release_queue") is Array or not s.get("recovery_armed") is bool:
		return false
	for key in ["fragment_epoch_s", "eject_mps", "spin_rad_s"]:
		if not Assembly.number(s.get(key)):
			return false
	if s.fragment_epoch_s < 0 or s.eject_mps < 0:
		return false
	var seen := {}
	var previous := -1
	var released := 0.0
	var epoch := 0.0
	for i in s.fragments.size():
		var f: Variant = s.fragments[i]
		if not Recovery.valid(f, s.fragment_epoch_s, hz) or f.id != i + 1:
			return false
		var index := int(f.stage_index)
		if index < previous or index > s.stage or index >= s.design.stages.size() or f.release_s < epoch:
			return false
		previous = index
		epoch = f.release_s
		var original: Dictionary = s.design.stages[index]
		if f.kit_id:
			if seen.has(int(f.kit_id)):
				return false
			var matched := false
			for p in original.get("attachments", []):
				if p.id == f.kit_id:
					var item: Dictionary = Assembly.PARTS[p.part_id]
					if f.dry_kg != item.dry_kg or f.fuel_kg > item.fuel_kg or f.area_m2 != item.area_m2:
						return false
					matched = true
					break
			if not matched:
				return false
			seen[int(f.kit_id)] = true
		else:
			if index >= s.stage:
				return false
			var live := effective(s, index)
			if f.dry_kg != live.dry_kg or f.fuel_kg > live.fuel_kg or absf(f.area_m2 - live.area_m2) > 1e-10:
				return false
			previous += 1
		released += f.mass_kg
		f.id = int(f.id)
		f.kit_id = int(f.kit_id)
		f.stage_index = index
		f.tick = int(f.tick)
	# Earlier saves can already contain dropped mass with no fragment history.
	if not s.fragments.is_empty():
		var previous_kg: Variant = s.get("prior_dropped_kg", 0.0)
		if not Assembly.number(previous_kg) or previous_kg < 0:
			return false
		if absf(released + previous_kg - s.dropped_kg) > 1e-6:
			return false
	elif s.has("prior_dropped_kg"):
		return false
	return _sequence(s)


# Separate all children from the same pre-impulse state. A legacy point-mass
# stage keeps its original trajectory and carries a passive recovery body.
static func perform(s: Dictionary, order: Dictionary, epoch: float, surface: float) -> void:
	var index := int(s.stage)
	if s.fragments.is_empty():
		s.prior_dropped_kg = s.dropped_kg
	var active := effective(s, index)
	var whole: bool = order.action == STAGE
	var rigid: bool = articulated(s.design) and s.altitude_m > 0.0 \
		and (s.eject_mps > 0.0 or s.spin_rad_s != 0.0 or not whole)
	var bodies := Split.impulse(s, active, order.ids, whole, surface) if rigid else []
	var released := []
	if whole:
		released.append({"id": 0, "name": order.name, "dry_kg": active.dry_kg, "fuel_kg": s.stage_fuel_kg,
			"area_m2": active.area_m2})
	else:
		var fill: float = s.stage_fuel_kg / float(active.fuel_kg)
		for p in Assembly.parts(active):
			if p.id in order.ids:
				p.fuel_kg *= fill
				released.append(p)
	for i in released.size():
		var unit: Dictionary = released[i]
		var body: Dictionary = bodies[i + 1] if rigid else {}
		if unit.dry_kg + unit.fuel_kg == 0.0:
			if s.fragments.is_empty():
				s.erase("prior_dropped_kg")
			continue
		var f := Recovery.body(s, unit, epoch, body)
		s.fragments.append(f)
		s.dropped_kg += f.mass_kg
		s.mass_kg -= f.mass_kg
		s.fuel_kg = maxf(0.0, s.fuel_kg - f.fuel_kg)
		s.stage_fuel_kg = maxf(0.0, s.stage_fuel_kg - f.fuel_kg)
	if rigid:
		Split.apply(s, bodies[0])
	if whole:
		s.stage += 1
		s.stage_fuel_kg = 0.0
		if s.stage < s.design.stages.size():
			s.stage_fuel_kg = float(s.design.stages[s.stage].fuel_kg)
		else:
			s.fuel_kg = 0.0
			s.mass_kg = float(s.design.payload_kg)
			s.throttle = 0.0
	prune(s)


# An impulsive route burn can exhaust a stage before it reaches its target
# velocity. Place the inert fragment at the burn's body-local position with
# the unperformed portion of the tangential burn removed.
static func route_drop(s: Dictionary, marker: Dictionary, left: float) -> void:
	var pose: Dictionary = marker.pose
	var local := s.duplicate()
	local.altitude_m = pose.altitude_m
	local.angle_rad = pose.angle_rad
	local.vertical_mps = pose.vertical_mps
	local.horizontal_mps = pose.horizontal_mps + (left if marker.kind in ["capture", "phase_end"] else -left)
	local.spin_rad_s = 0.0
	local.pitch_deg = 90.0
	var stage := effective(s, s.stage)
	var unit := {"id": 0, "name": "Stage %02d" % (s.stage + 1), "dry_kg": stage.dry_kg,
		"fuel_kg": s.stage_fuel_kg, "area_m2": stage.area_m2}
	var fragment := Recovery.body(local, unit, marker.epoch, {})
	fragment.primary = pose.body
	if s.fragments.is_empty():
		s.prior_dropped_kg = s.dropped_kg
	s.fragments.append(fragment)

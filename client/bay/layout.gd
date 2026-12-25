extends RefCounted
## Model-space presentation of yard/1 and yard/2. All lengths are illustrative metres.
## A spread changes display offsets only. Keep the assembled axial coordinates
## for mass properties and the real firing order for the interface loads.

const Yard = preload("res://core/yard/yard.gd")
const Assembly = preload("res://core/structures/assembly.gd")
const POD_RADIUS := Assembly.POD_RADIUS
const POD_HEIGHT := Assembly.POD_HEIGHT
const GAP := 1.15


static func _part(parts: Array, index: int, serial: int, kind: String, id: String,
		height: float, radius: float, dry: float, fuel: float, gap: float) -> void:
	var start := 0.0
	if not parts.is_empty():
		var prev: Dictionary = parts.back()
		start = prev.base_m + prev.height_m
	parts.append({"index": index, "serial": serial, "kind": kind, "id": id, "height_m": height,
		"base_m": start, "y": start + parts.size() * gap, "radius_m": radius, "dry_kg": dry,
		"wet_kg": dry + fuel, "centre_m": start + height * 0.5})


static func arrange(draft: Dictionary, spread: bool) -> Dictionary:
	var gap := GAP if spread else 0.0
	var stats := Yard.stats(draft)
	var parts := []
	var mounts := []
	var hardware := []
	var low := 0.0
	var high := 0.0
	var girth := 0.0
	for i in draft.stages.size():
		var stage: Dictionary = draft.stages[i]
		var r := Assembly.core_radius(stage)
		var engine: Dictionary = Yard.ENGINES[stage.engine_id]
		var tank: Dictionary = Yard.TANKS[stage.tank_id]
		var length := Assembly.tank_height(stage)
		_part(parts, i, stage.serial, "Engine", stage.engine_id, Assembly.engine_height(stage),
			r, engine.kg, 0, gap)
		_part(parts, i, stage.serial, "Tank", stage.tank_id, length, r, tank.kg, tank.fuel_kg, gap)
		for p in Assembly.parts(stage):
			p.y_m += parts[-1].y - Assembly.engine_height(stage)
			p.stage_index = i
			low = minf(low, p.y_m - 0.5 * p.height_m)
			high = maxf(high, p.y_m + 0.5 * p.height_m)
			girth = maxf(girth, sqrt(p.x_m ** 2 + p.z_m ** 2) + p.radius_m)
			hardware.append(p)
		# Ignition force transmitted to the upper stack in an axial, rigid,
		# freely accelerating rocket. Area is the catalogue's projected area.
		var total: float = stats.stages[i].ignition_kg
		var carried: float = total - stage.dry_kg - stage.fuel_kg
		var force: float = carried * stage.thrust_n / total
		mounts.append({"index": i, "serial": stage.serial, "force_n": force,
			"pressure_pa": force / tank.area_m2, "carried_kg": carried,
			"y": parts[-1].y + length + 0.5 * gap})
	_part(parts, -1, 0, "Payload", draft.cargo_id, POD_HEIGHT, POD_RADIUS, draft.payload_kg, 0, gap)
	var review := Assembly.review(draft)
	high = maxf(high, parts[-1].y + POD_HEIGHT)
	return {"parts": parts, "mounts": mounts, "length_m": parts[-1].base_m + POD_HEIGHT,
		"span_m": high - low, "low_m": low, "girth_m": girth, "wet_kg": stats.wet_kg, "dry_kg": stats.dry_kg,
		"wet_m": review.wet.y_m, "dry_m": review.dry.y_m, "review": review, "hardware": hardware}


static func display_height(layout: Dictionary, axial_m: float) -> float:
	for p in layout.parts:
		if axial_m <= p.base_m + p.height_m:
			return p.y + axial_m - p.base_m
	return axial_m

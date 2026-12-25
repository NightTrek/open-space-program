extends RefCounted
## Model-space presentation of yard/1. All lengths are illustrative metres.
## A spread changes display offsets only. Keep the assembled axial coordinates
## for mass properties and the real firing order for the interface loads.

const Yard = preload("res://core/yard/yard.gd")
const POD_RADIUS := 1.073
const POD_HEIGHT := 3.08
const ENGINE_LENGTH := {"wren": 1.07, "kite": 1.37, "towline": 1.74, "anchor": 2.01}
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
	for i in draft.stages.size():
		var stage: Dictionary = draft.stages[i]
		var r := sqrt(stage.area_m2 / PI)
		var engine: Dictionary = Yard.ENGINES[stage.engine_id]
		var tank: Dictionary = Yard.TANKS[stage.tank_id]
		var length: float = stage.fuel_kg / (1000.0 * stage.area_m2) + 1.53 * r + 0.74
		_part(parts, i, stage.serial, "Engine", stage.engine_id, ENGINE_LENGTH[stage.engine_id],
			r, engine.kg, 0, gap)
		_part(parts, i, stage.serial, "Tank", stage.tank_id, length, r, tank.kg, stage.fuel_kg, gap)
		# Ignition force transmitted to the upper stack in an axial, rigid,
		# freely accelerating rocket. Area is the catalogue's projected area.
		var total: float = stats.stages[i].ignition_kg
		var carried: float = total - stage.dry_kg - stage.fuel_kg
		var force: float = carried * stage.thrust_n / total
		mounts.append({"index": i, "serial": stage.serial, "force_n": force,
			"pressure_pa": force / stage.area_m2, "carried_kg": carried,
			"y": parts[-1].y + length + 0.5 * gap})
	_part(parts, -1, 0, "Payload", draft.cargo_id, POD_HEIGHT, POD_RADIUS, draft.payload_kg, 0, gap)
	var wet_moment := 0.0
	var dry_moment := 0.0
	for p in parts:
		wet_moment += p.centre_m * p.wet_kg
		dry_moment += p.centre_m * p.dry_kg
	return {"parts": parts, "mounts": mounts, "length_m": parts[-1].base_m + POD_HEIGHT,
		"span_m": parts[-1].y + POD_HEIGHT, "wet_kg": stats.wet_kg, "dry_kg": stats.dry_kg,
		"wet_m": wet_moment / stats.wet_kg, "dry_m": dry_moment / stats.dry_kg}


static func display_height(layout: Dictionary, axial_m: float) -> float:
	for p in layout.parts:
		if axial_m <= p.base_m + p.height_m:
			return p.y + axial_m - p.base_m
	return axial_m

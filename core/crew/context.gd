extends RefCounted
## Read-only host adapter. Stable tags own custody, never the selected row.
## The host may supply persistent tags when it physically reorders its arrays.
const Vehicle = preload("res://core/flight/vehicle.gd")


static func ship_tag(world, index: int) -> String:
	if world.has_method("crew_ship_tag"):
		return world.crew_ship_tag(index)
	if world.has_method("pod_tag"):
		return world.pod_tag(index)
	return "flight-%d" % (index + 1)


static func air_tag(world, index: int) -> String:
	if world.has_method("crew_air_tag"):
		return world.crew_air_tag(index)
	return "air-%d" % (index + 1)


static func _bay(kind: String, name: String, port: String, phase: String, active: bool, elapsed: float) -> Dictionary:
	return {"name": name, "kind": kind, "port": port, "phase": phase, "active": active,
		"flight_s": elapsed, "linked": [], "hatch_open": true, "pressurized": true, "field": {},
		"frame": port, "position_m": [0.0, 0.0, 0.0], "velocity_mps": [0.0, 0.0, 0.0]}


static func _polar(bay: Dictionary, s: Dictionary) -> void:
	var radius: float = Vehicle.RADIUS + s.altitude_m
	var c := cos(s.angle_rad)
	var t := sin(s.angle_rad)
	bay.frame = "vela"
	bay.position_m = [radius * c, radius * t, 0.0]
	bay.velocity_mps = [s.vertical_mps * c - s.horizontal_mps * t,
		s.vertical_mps * t + s.horizontal_mps * c, 0.0]


static func _local_trip(bay: Dictionary, sortie, epoch: float) -> void:
	var route = sortie.get("route")
	if route and route.active():
		bay.phase = route.state.phase
		bay.active = true
		var point: Dictionary = route.carrier_position(epoch)
		if not point.is_empty():
			bay.frame = point.get("frame", "star")
			bay.position_m = [point.x_m, point.y_m, 0.0]
			bay.velocity_mps = [point.vx_mps, point.vy_mps, 0.0]
	var trip = sortie.get("trip")
	if not trip or trip.state.phase not in ["eva", "rover"]:
		return
	var s: Dictionary = trip.state
	var y := 0.0
	if trip.get("terrain"):
		y = trip.terrain.height(s.px, s.pz)
	bay.field = {"kind": "field", "mode": s.phase, "frame": "skein-local",
		"position_m": [s.px, y, s.pz], "velocity_mps": [s.p_vx, 0.0, s.p_vz],
		"sample_kg": s.sample_kg - s.stowed_kg, "walk_m": s.walk_m, "drive_m": s.drive_m}


static func _airplane(s: Dictionary, port: String, i: int) -> Dictionary:
	var bay := _bay("aircraft", "Petrel %02d" % (i + 1), port, s.phase, s.surface == "air", s.elapsed_s)
	bay.frame = "vela-cairn-local"
	bay.flight_active = s.get("flight_active", false)
	# Transform only the short lever arm in local precision. Add to the
	# host's double-precision coordinates after applying v_h = v + ω × r.
	var door := Vector3(-0.5, 0.9, 0.65)
	var r: Array = s.rates_rad_s
	var w := Vector3(r[0], r[1], r[2])
	var q: Array = s.attitude
	var rotation := Quaternion(q[0], q[1], q[2], q[3]).normalized()
	var offset := rotation * door
	var velocity := rotation * w.cross(door)
	for axis in 3:
		bay.position_m[axis] = s.position_m[axis] + offset[axis]
		bay.velocity_mps[axis] = s.velocity_mps[axis] + velocity[axis]
	return bay


static func build(world) -> Dictionary:
	var context := {"clock_s": world.clock_s, "vessels": {}, "selected": ""}
	var bays: Dictionary = context.vessels
	for base in ["cairn", "shoal", "alder", "skein", "orra"]:
		bays[base] = _bay("base", base.capitalize(), base, "base", false, 0.0)
	if world.get("loom"):
		bays["loom"] = _bay("station", "Loom", "loom", "station", false, 0.0)
		_polar(bays.loom, world.loom.state)
	var sorties = world.get("sorties")
	for i in world.ships.size():
		var tag := ship_tag(world, i)
		var s: Dictionary = world.ships[i].state
		var port: String = world.port(i)
		var flying: bool = s.phase not in ["pad", "landed", "crashed"]
		var label := "%s %02d" % [world.plans[i].name, i + 1]
		var bay := _bay("ship", label, port, s.phase, flying, s.elapsed_s + s.partial_tick / Vehicle.HZ)
		_polar(bay, s)
		if sorties is Array and i < sorties.size():
			_local_trip(bay, sorties[i], world.clock_s)
		if bays.has(tag):
			return {}
		bays[tag] = bay
		if i == world.selected:
			context.selected = tag
	if world.get("approaches") is Array:
		for i in world.approaches.size():
			var joint = world.approaches[i]
			if joint.active and joint.state.locked:
				var a := ship_tag(world, i)
				var b := "loom" if world.targets[i] < 0 else ship_tag(world, world.targets[i])
				bays[a].linked.append(b)
				bays[b].linked.append(a)
	var aircraft = world.get("aircraft")
	if aircraft is Array:
		for i in aircraft.size():
			var tag := air_tag(world, i)
			if bays.has(tag):
				return {}
			var s: Dictionary = aircraft[i].state
			for deck in s.decks:
				if not bays.has(deck.id):
					bays[deck.id] = _bay("base", deck.name, deck.id, "base", false, 0.0)
			var port: String = world.air_port(i) if world.has_method("air_port") else s.deck_id
			bays[tag] = _airplane(s, port, i)
			if context.selected.is_empty():
				context.selected = tag
	return context

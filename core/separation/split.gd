extends RefCounted
## Planar rigid release in the launch stack's service frame. X points to the
## right of the axis, Y points to the nose and positive spin is about +Z.
## All positions, velocities, times, masses and inertias are SI binary64.

const Assembly = preload("res://core/structures/assembly.gd")
const Stock = preload("res://core/yard/catalogue.gd")


static func _body(kit: Dictionary = {}) -> Dictionary:
	return {"kit": kit, "kg": 0.0, "x": 0.0, "y": 0.0, "izz": 0.0,
		"jx": 0.0, "jy": 0.0, "couple": 0.0, "fx": 0.0, "thrust": 0.0}


static func _add(body: Dictionary, kg: float, x: float, y: float, radius: float,
		height: float, thrust := 0.0) -> void:
	var total: float = body.kg + kg
	var dx: float = x - body.x
	var dy: float = y - body.y
	var reduced: float = kg * body.kg / total
	body.izz += kg * (3 * radius * radius + height * height) / 12.0 + reduced * (dx * dx + dy * dy)
	body.x += kg * dx / total
	body.y += kg * dy / total
	body.kg = total
	body.fx += x * thrust
	body.thrust += thrust


# A manifold drains its tanks proportionally. The first entry contains
# everything retained, including all full upper stages and current cargo.
static func components(s: Dictionary, active: Dictionary, drop: Array, whole: bool) -> Array:
	var hold := _body()
	var bodies := [hold]
	var shell := _body() if whole else hold
	if whole:
		bodies.append(shell)
	var y := 0.0
	for i in range(s.stage, s.design.stages.size()):
		var live: bool = i == s.stage
		var stage: Dictionary = active if live else s.design.stages[i]
		var parent: Dictionary = shell if live else hold
		var fill: float = s.stage_fuel_kg / float(stage.fuel_kg) if live and stage.fuel_kg else 1.0
		var h := Assembly.engine_height(stage)
		var r := Assembly.core_radius(stage)
		var t := Assembly.tank_height(stage)
		var tank: Dictionary = Stock.TANKS[stage.tank_id]
		var motor: Dictionary = Stock.ENGINES[stage.engine_id]
		_add(parent, motor.kg, 0.0, y + 0.5 * h, r, h, motor.thrust_n if live else 0.0)
		_add(parent, tank.kg + fill * tank.fuel_kg, 0.0, y + h + 0.5 * t, r, t)
		for p in Assembly.parts(stage):
			var part := parent
			if live and p.id in drop:
				part = _body(p)
				bodies.append(part)
			_add(part, p.dry_kg + fill * p.fuel_kg, p.x_m, y + p.y_m,
				p.radius_m, p.height_m, p.thrust_n if live else 0.0)
		y += h + t
	_add(hold, s.design.payload_kg, 0.0, y + Assembly.POD_HEIGHT * 0.5,
		Assembly.POD_RADIUS, Assembly.POD_HEIGHT)
	return bodies


static func _kick(b: Dictionary, x: float, y: float, jx: float, jy: float) -> void:
	b.jx += jx
	b.jy += jy
	b.couple += (x - b.x) * jy - (y - b.y) * jx


static func _pose(s: Dictionary, b: Dictionary, cx: float, cy: float, surface: float) -> void:
	var pitch := deg_to_rad(s.pitch_deg)
	var cosine := cos(pitch)
	var sine := sin(pitch)
	var dx: float = b.x - cx
	var dy: float = b.y - cy
	# Point velocity plus impulse. Use the same pre-release angular rate
	# for every fragment before translating to each new polar basis.
	var vx: float = -s.spin_rad_s * dy + b.jx / b.kg
	var vy: float = s.spin_rad_s * dx + b.jy / b.kg
	var r: float = surface + s.altitude_m + cosine * dy - sine * dx
	var tangent := cosine * dx + sine * dy
	var turn := atan2(tangent, r)
	var radial: float = s.vertical_mps + cosine * vy - sine * vx
	var east: float = s.horizontal_mps + cosine * vx + sine * vy
	b.altitude_m = maxf(0.0, sqrt(r * r + tangent * tangent) - surface)
	b.angle_rad = s.angle_rad + turn
	b.vertical_mps = radial * cos(turn) + east * sin(turn)
	b.horizontal_mps = east * cos(turn) - radial * sin(turn)
	b.pitch_deg = s.pitch_deg - rad_to_deg(turn)
	b.spin_rad_s = s.spin_rad_s + b.couple / b.izz


static func impulse(s: Dictionary, active: Dictionary, drop: Array, whole: bool, surface: float) -> Array:
	var bodies := components(s, active, drop, whole)
	var hold: Dictionary = bodies[0]
	var total := 0.0
	var cx := 0.0
	var cy := 0.0
	for b in bodies:
		total += b.kg
		cx += b.kg * b.x
		cy += b.kg * b.y
	for i in range(1, bodies.size()):
		var b: Dictionary = bodies[i]
		var x := 0.0
		var y := Assembly.core_height(active)
		var right := 0.0
		var aft := -1.0
		if not whole:
			# The planar ejector is canted aft for fore/aft sockets. Its
			# lateral component reverses for an opposite-handed mounting.
			right = sin(b.kit.angle_rad)
			aft = -absf(cos(b.kit.angle_rad))
			x = right * b.kit.core_radius_m
			y = b.kit.y_m
		var j: float = s.eject_mps * b.kg * hold.kg / (b.kg + hold.kg)
		_kick(b, x, y, j * right, j * aft)
		_kick(hold, x, y, -j * right, -j * aft)
	for b in bodies:
		_pose(s, b, cx / total, cy / total, surface)
	return bodies


static func apply(s: Dictionary, b: Dictionary) -> void:
	for key in ["altitude_m", "angle_rad", "vertical_mps", "horizontal_mps", "pitch_deg", "spin_rad_s"]:
		s[key] = b[key]
	s.max_altitude_m = maxf(s.altitude_m, s.max_altitude_m)


# Store raw first and second moments for an empty and a filled stage.
# They interpolate exactly for the shared manifold's proportional draw.
static func curve(s: Dictionary, active: Dictionary) -> Dictionary:
	if active.get("attachments", []).is_empty():
		return {}
	var copy := s.duplicate()
	copy.stage_fuel_kg = 0.0
	var dry: Dictionary = components(copy, active, [], false)[0]
	copy.stage_fuel_kg = active.fuel_kg
	var wet: Dictionary = components(copy, active, [], false)[0]
	for b in [dry, wet]:
		b.second = b.izz + b.kg * (b.x * b.x + b.y * b.y)
		b.mx = b.x * b.kg
		b.my = b.y * b.kg
	return {"dry": dry, "wet": wet, "capacity": active.fuel_kg}


static func angular_acceleration(c: Dictionary, fuel: float, throttle: float) -> float:
	var t: float = fuel / c.capacity
	var kg := lerpf(c.dry.kg, c.wet.kg, t)
	var x := lerpf(c.dry.mx, c.wet.mx, t) / kg
	var y := lerpf(c.dry.my, c.wet.my, t) / kg
	var izz := lerpf(c.dry.second, c.wet.second, t) - kg * (x * x + y * y)
	return throttle * (c.wet.fx - x * c.wet.thrust) / izz

extends RefCounted
## Camera-relative geometry for the patched planar solver. Keep endpoint
## subtractions in scalar binary64 until their common orbital origin is gone.

const Route = preload("res://core/routes/route.gd")
const Paths = preload("res://core/routes/paths.gd")
const ORDER := ["vela", "skein", "orra", "star"]


static func relative(a: Dictionary, b: Dictionary) -> Vector3:
	return Vector3(a.x_m - b.x_m, 0, b.y_m - a.y_m)


static func bearing(angle: float) -> Vector3:
	return Vector3(cos(angle), 0, -sin(angle))


static func sample(ship: Dictionary, route: Route, epoch: float) -> Dictionary:
	var p: Dictionary
	if route and route.active():
		var body: String = route.position(epoch).body
		p = route.position(epoch, body)
	else:
		p = Paths.polar(Route.BODIES.vela.radius_m + ship.get("altitude_m", 0.0),
			ship.get("angle_rad", 0.0), ship.get("vertical_mps", 0.0), ship.get("horizontal_mps", 0.0))
		p.body = "vela"
		p.altitude_m = p.radius_m - Route.BODIES.vela.radius_m
		p.leg = "coast"
	var data := {}
	var carrier := p
	if route and route.active():
		carrier = route.carrier_position(epoch, p.body)
	for target in ORDER:
		var b := Route.ephemeris(target, epoch, p.body)
		var dx: float = b.x_m - p.x_m
		var dy: float = b.y_m - p.y_m
		var distance := sqrt(dx * dx + dy * dy)
		var unit := relative(b, p).normalized()
		var sine := minf(1.0, Route.BODIES[target].radius_m / distance)
		var star := Route.ephemeris("star", epoch, target)
		var sun := bearing(star.angle_rad)
		var phase := 1.0 if target == "star" else (1.0 - sun.dot(unit)) * 0.5
		var shadow := Vector4(0, 0, 0, 0)
		if target in ["vela", "skein"]:
			var other := "skein" if target == "vela" else "vela"
			var c := Route.ephemeris(other, epoch, target)
			var radius: float = Route.BODIES[target].radius_m
			shadow = Vector4(c.x_m / radius, 0, -c.y_m / radius, Route.BODIES[other].radius_m / radius)
		data[target] = {"direction": unit, "range_m": distance, "half_rad": asin(sine),
			"sine": sine, "sun": sun, "phase": phase, "shadow": shadow, "blocked_by": ""}
	for target in ORDER:
		var here: Dictionary = data[target]
		for other in ORDER:
			var near: Dictionary = data[other]
			if near.range_m >= here.range_m:
				continue
			if here.direction.angle_to(near.direction) + here.half_rad < near.half_rad:
				here.blocked_by = other
	var direct := 1.0
	for body in ["vela", "skein", "orra"]:
		var near: Dictionary = data[body]
		if near.range_m < data.star.range_m:
			direct = minf(direct, sunlight(data.star.half_rad, near.half_rad,
				near.direction.angle_to(data.star.direction)))
	return {"vantage": p, "discs": data, "direct": direct, "carrier_delta": relative(carrier, p),
		"carrier_angle": carrier.angle_rad}


# Test the line segment to a nearby companion against each visible limb.
# Hardware and celestial bodies use separate render passes, so the sky
# cannot depth-test a mesh automatically.
static func obstructed(delta: Vector3, discs: Dictionary) -> bool:
	var ray := delta.normalized()
	var length := delta.length()
	for id in discs:
		var b: Dictionary = discs[id]
		var radius: float = Route.BODIES[id].radius_m
		if b.range_m - radius >= length:
			continue
		var forward: float = b.range_m * ray.dot(b.direction)
		var offset: float = b.range_m * ray.cross(b.direction).length()
		if forward > 0.0 and offset < radius and forward - sqrt(radius ** 2 - offset ** 2) < length:
			return true
	return false


# Fraction of the stellar disc left visible by an intervening circular limb.
# Angular distances approximate a flat focal plane over the small stellar disc.
static func sunlight(r: float, b: float, gap: float) -> float:
	if gap >= r + b:
		return 1.0
	if gap <= absf(b - r):
		return 0.0 if b >= r else 1.0 - b * b / (r * r)
	var s := (gap * gap + r * r - b * b) / (2.0 * gap)
	var h := sqrt(maxf(0.0, r * r - s * s))
	var common := r * r * acos(clampf(s / r, -1.0, 1.0)) + b * b * acos(clampf((gap - s) / b, -1.0, 1.0))
	return clampf(1.0 - (common - gap * h) / (PI * r * r), 0.0, 1.0)

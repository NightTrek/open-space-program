extends RefCounted
## Spring-damper landing gear and four buoyancy samples on the twin floats.
## Contact forces are accumulated in body axes at their physical locations.
const Axes = preload("res://core/aviation/axes.gd")
const RHO := 1025.0
const FLOAT_DEPTH := 0.8


static func along(deck: Dictionary) -> Array:
	var h := deg_to_rad(deck.heading_deg)
	return [cos(h), -sin(h), 0.0]


static func contains(deck: Dictionary, point: Array, margin := 0.0) -> bool:
	var a := along(deck)
	var dx: float = point[0] - deck.center_m[0]
	var dy: float = point[1] - deck.center_m[1]
	return absf(a[0] * dx + a[1] * dy) <= deck.length_m * 0.5 + margin and (
		absf(a[1] * dx - a[0] * dy) <= deck.width_m * 0.5 + margin)


static func _apply(s: Dictionary, axes: Array, out: Dictionary, point: Array,
		velocity: Array, depth: float, surface: String, kind: String) -> void:
	var angle := atan2(axes[0][1], axes[0][0])
	if kind == "nose":
		angle -= 0.42 * s.rudder / (1.0 + pow(s.ground_speed_mps / 12.0, 2))
	elif surface == "water" and point[0] < 0:
		angle += 0.22 * s.rudder
	var c := cos(angle)
	var d := sin(angle)
	var u: float = velocity[0] * c + velocity[1] * d
	var v: float = velocity[1] * c - velocity[0] * d
	var forward: float
	var lateral: float
	var normal: float
	var sink: float = -velocity[2]
	if surface == "deck":
		if kind != "hull":
			out.compression_m = maxf(out.compression_m, depth)
		var stiffness := 110000.0 if kind == "nose" else 210000.0
		var damping := 12600.0 if kind == "nose" else 22500.0
		normal = maxf(0.0, stiffness * depth + damping * sink)
		var friction: float = 0.55 if kind == "hull" else 0.018 + 0.68 * s.brake
		forward = -friction * tanh(u / 0.32)
		lateral = -0.75 * tanh(v / 0.6)
		var bound := maxf(1.0, sqrt(forward * forward + lateral * lateral) / 0.8)
		forward *= normal / bound
		lateral *= normal / bound
	else:
		var area: float = s.design.float_m2 * 0.25
		var wet := minf(1.0, depth / FLOAT_DEPTH)
		var buoyant := RHO * area * FLOAT_DEPTH * 9.375
		var planing := 0.5 * RHO * area * 0.07 * u * u
		var heave := 1.7 * sqrt((buoyant + planing) / FLOAT_DEPTH * s.mass_kg * 0.25)
		normal = maxf(0.0, wet * (buoyant + planing) + heave * smoothstep(0.0, 0.08, wet) * sink)
		forward = -0.5 * RHO * area * wet * (0.018 + 0.03 * s.gear) * u * absf(u)
		lateral = -0.5 * RHO * area * wet * 0.65 * v * absf(v)
		out.displaced_m3 += area * FLOAT_DEPTH * wet
	var force := Axes.body(axes, [c * forward - d * lateral, d * forward + c * lateral, normal])
	Axes.accumulate(out.force, force)
	Axes.accumulate(out.moment, Axes.cross(point, force))
	out.normal_n += normal
	out.sink_mps = maxf(out.sink_mps, sink)
	out.surface = surface


static func _point(s: Dictionary, axes: Array, out: Dictionary, deck: Dictionary,
		point: Array, kind: String) -> void:
	var offset := Axes.world(axes, point)
	var world := Axes.add(s.position_m, offset)
	var height := 0.0
	var surface := "water"
	if deck and contains(deck, world):
		height = deck.center_m[2]
		surface = "deck"
	elif kind != "hull":
		return
	var depth: float = height - world[2]
	if depth <= 0.0:
		return
	var velocity := Axes.add(s.velocity_mps, Axes.world(axes, Axes.cross(s.rates_rad_s, point)))
	if surface == "deck":
		out.deck_id = deck.id
	_apply(s, axes, out, point, velocity, depth, surface, kind)


static func loads(s: Dictionary, axes: Array) -> Dictionary:
	var out := {"force": [0.0, 0.0, 0.0], "moment": [0.0, 0.0, 0.0], "surface": "air",
		"normal_n": 0.0, "sink_mps": 0.0, "displaced_m3": 0.0, "deck_id": "", "compression_m": 0.0}
	var deck := {}
	for candidate in s.decks:
		if s.position_m[2] >= candidate.center_m[2] and contains(candidate, s.position_m, 5.0):
			deck = candidate
			break
	if not deck and s.position_m[2] > 4.0:
		return out
	if deck:
		var z: float = -0.45 - 1.45 * s.gear
		_point(s, axes, out, deck, [2.65, 0.0, z], "nose")
		for side in [-1, 1]:
			_point(s, axes, out, deck, [-0.7, 1.85 * side, z], "main")
	for side in [-1, 1]:
		for x in [-2.2, 2.2]:
			_point(s, axes, out, deck, [x, 1.5 * side, -1.25], "hull")
	return out

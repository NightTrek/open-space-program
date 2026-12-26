extends RefCounted
## A private index over a bound assembly. Each member keeps the original live
## state record. Geometry and role membership last only until the next bind.
const Table := preload("res://core/rigid/inertia.gd")
const Inertia := Table.Part


class Surface:
	var normal: Vector3
	var chord: Vector3
	var control: String
	var deflect_rad: float
	var cl_alpha: float
	var cl_max: float
	var cd0: float
	var induced: float
	var area_m2: float

	func _init(d: Dictionary, basis: Basis) -> void:
		normal = basis * d.normal
		chord = basis * d.chord
		control = d.control
		deflect_rad = d.deflect_rad
		cl_alpha = d.cl_alpha
		cl_max = d.cl_max
		cd0 = d.cd0
		induced = PI * d.aspect * 0.82
		area_m2 = d.area_m2


class Member:
	var r: Dictionary
	var p: Vector3
	var basis: Basis
	var inverse_basis: Basis
	var forward_drag: float
	var reverse_drag: float
	var side_x: float
	var side_z: float
	var surfaces: Array[Surface] = []
	var gear: bool
	var chute: bool
	var specs: Dictionary

	func _init(a: Dictionary) -> void:
		r = a.r
		p = a.p
		basis = a.b
		inverse_basis = basis.transposed()
		var d: Dictionary = a.d
		var drag_area: float = d.aero.area_m2 * d.aero.cd
		forward_drag = drag_area * a.forward
		reverse_drag = drag_area * a.reverse
		var size: Vector3 = d.size_m
		side_x = size.y * size.z
		side_z = size.y * size.x
		for surface in d.surfaces:
			surfaces.append(Surface.new(surface, basis))
		gear = not d.gear.is_empty()
		chute = d.shape == "chute"
		specs = d.specs


var members: Array[Member] = []
var inertia: Array[Inertia] = []
var feed := {}
var motors: Array[Dictionary] = []
var repeated_motors := false
var wheels := {}
var staged := {}
var _moments: Table


func _init(rows: Dictionary) -> void:
	# Keep the stable ID order, including across propellant pools. Membership
	# uses installed capacity so an empty engine still reports starvation.
	var models := {}
	for a in rows.values():
		members.append(Member.new(a))
		inertia.append(Inertia.new(a))
		if not a.r.enabled:
			continue
		var engine: bool = not a.d.engine.is_empty()
		if engine:
			motors.append(a)
			if not repeated_motors:
				repeated_motors = models.has(a.r.part_id)
				models[a.r.part_id] = true
		if engine or a.d.fuel_kg > 0.0:
			feed[a.r.id] = a
		if a.d.specs.has("momentum_nms"):
			wheels[a.r.id] = a
		if engine or a.d.specs.has("release_ns"):
			staged[a.r.id] = a
	_moments = Table.new(inertia)


func has_lit_motor() -> bool:
	# Stage commands change ignition in place. A lit motor can still be
	# spooling down, running on solid fuel, or starved of propellant.
	for a in motors:
		if a.r.lit:
			return true
	return false


func properties() -> Dictionary:
	return _moments.properties()


# Retain the standalone entry point for callers with prebound parts.
static func measure(parts: Array[Inertia]) -> Dictionary:
	return Table.new(parts).properties()

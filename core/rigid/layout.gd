extends RefCounted
## A private index over a bound assembly. Each member keeps the original live
## state record. Geometry and role membership last only until the next bind.
const F := preload("res://core/rigid/frame.gd")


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


class Inertia:
	var r: Dictionary
	var dry: float
	# Local SI positions and unit tensor entries must remain binary64.
	var x: float
	var y: float
	var z: float
	var xx: float
	var yy: float
	var zz: float
	var xy: float
	var xz: float
	var yz: float

	func _init(a: Dictionary) -> void:
		r = a.r
		dry = a.d.dry_kg
		x = r.p_m[0]
		y = r.p_m[1]
		z = r.p_m[2]
		xx = a.unit[0]
		yy = a.unit[1]
		zz = a.unit[2]
		xy = a.unit[3]
		xz = a.unit[4]
		yz = a.unit[5]


var members: Array[Member] = []
var inertia: Array[Inertia] = []
var feed := {}
var motors: Array[Dictionary] = []
var wheels := {}
var staged := {}


func _init(rows: Dictionary) -> void:
	# Keep the stable ID order, including across propellant pools. Membership
	# uses installed capacity so an empty engine still reports starvation.
	for a in rows.values():
		members.append(Member.new(a))
		inertia.append(Inertia.new(a))
		if not a.r.enabled:
			continue
		var engine: bool = not a.d.engine.is_empty()
		if engine:
			motors.append(a)
		if engine or a.d.fuel_kg > 0.0:
			feed[a.r.id] = a
		if a.d.specs.has("momentum_nms"):
			wheels[a.r.id] = a
		if engine or a.d.specs.has("release_ns"):
			staged[a.r.id] = a


func has_lit_motor() -> bool:
	# Stage commands change ignition in place. A lit motor can still be
	# spooling down, running on solid fuel, or starved of propellant.
	for a in motors:
		if a.r.lit:
			return true
	return false


func properties() -> Dictionary:
	return measure(inertia)


# Keep both reductions in row order. Grouping fixed masses into a single
# contribution changes floating point cancellation during long powered arcs.
static func measure(parts: Array[Inertia]) -> Dictionary:
	var mass := 0.0
	var fuel := 0.0
	var mx := 0.0
	var my := 0.0
	var mz := 0.0
	for part in parts:
		var contents: float = part.r.fuel_kg
		var kg := contents + part.dry
		mass += kg
		fuel += contents
		mx += kg * part.x
		my += kg * part.y
		mz += kg * part.z
	if mass <= 0.0 or not is_finite(mass):
		return {}
	var inv_mass := 1.0 / mass
	var cx := mx * inv_mass
	var cy := my * inv_mass
	var cz := mz * inv_mass
	var xx := 0.0
	var yy := 0.0
	var zz := 0.0
	var xy := 0.0
	var xz := 0.0
	var yz := 0.0
	for part in parts:
		var kg: float = part.r.fuel_kg + part.dry
		var x := part.x - cx
		var y := part.y - cy
		var z := part.z - cz
		var rr := x * x + y * y + z * z
		xx += kg * (part.xx + rr - x * x)
		yy += kg * (part.yy + rr - y * y)
		zz += kg * (part.zz + rr - z * z)
		xy += kg * (part.xy - x * y)
		xz += kg * (part.xz - x * z)
		yz += kg * (part.yz - y * z)
	var tensor := [xx, yy, zz, xy, xz, yz]
	var inverse := F.inverse(tensor)
	if inverse.is_empty():
		return {}
	return {"kg": mass, "fuel": fuel, "center": [cx, cy, cz], "at": Vector3(cx, cy, cz),
		"tensor": tensor, "inverse": inverse}

extends RefCounted
## Local-frame attachment math. A part's +Y points noseward. Radial
## connections keep longitudinal axes parallel where the joint permits.
const Catalog = preload("res://core/parts/catalog.gd")


static func socket(part_id: String, key: String) -> Dictionary:
	for port in Catalog.get_part(part_id).get("mounts", []):
		if port.id == key:
			return port
	return {}


## A surface normal is a direction. The float32 squared length can
## overflow or underflow even if every component is finite. Rescale in
## scalar precision when the usual path cannot produce a unit vector.
static func direction(normal: Vector3) -> Vector3:
	if not normal.is_finite() or normal == Vector3.ZERO:
		return Vector3.ZERO
	var unit := normal.normalized()
	if unit.is_normalized():
		return unit
	var size := maxf(absf(normal.x), maxf(absf(normal.y), absf(normal.z)))
	return Vector3(normal.x / size, normal.y / size, normal.z / size).normalized()


static func connector(part_id: String, normal: Vector3, key := "", exposed := []) -> Dictionary:
	if key:
		return socket(part_id, key)
	var mounts: Array = exposed if exposed else Catalog.get_part(part_id).get("mounts", [])
	var best := {}
	var score := -INF
	for port in mounts:
		if port.id == "root" and absf(normal.y) < 0.9:
			return port
		var value := -normal.dot(port.normal)
		if value > score:
			score = value
			best = port
	return best


static func _alignment(source: Vector3, target: Vector3) -> Basis:
	# A shortest arc near 180° can roll the second wing upside down around
	# an arbitrary axis. Pick a repeatable reference for every connector.
	var basis_for := func(normal: Vector3) -> Basis:
		var helper := Vector3.UP if absf(normal.y) < 0.99999 else Vector3.BACK
		var forward := normal.cross(helper).normalized()
		return Basis(normal, forward.cross(normal), forward)
	var from: Basis = basis_for.call(source)
	var to: Basis = basis_for.call(target)
	return to * from.transposed()


static func pose(host: Transform3D, anchor: Dictionary, mate: Dictionary, options: Dictionary, angle: float) -> Transform3D:
	var normal: Vector3 = anchor.normal.normalized()
	var tangent := Basis(Vector3.UP, angle)
	var twist := Basis(normal, options.get("twist_rad", 0.0))
	var align := _alignment(mate.normal.normalized(), -normal)
	var basis := (twist * align * Basis.from_euler(options.get("rotate_rad", Vector3.ZERO))).orthonormalized()
	var joint: Vector3 = anchor.position + normal * options.get("gap_m", 0.0)
	joint += options.get("translate_m", Vector3.ZERO)
	return host * Transform3D(tangent * basis, tangent * (joint - basis * mate.position))


static func repetitions(options: Dictionary) -> int:
	match options.get("symmetry", "single"):
		"single":
			return 1
		"mirror":
			return 2
		"radial":
			var count: Variant = options.get("count", 4)
			return count if count is int and count > 0 else 0
	return 0


static func pack(t: Transform3D) -> Array:
	# Preserve each stored single-precision column exactly. Repeated
	# saves do not have to re-derive a rotation from rounded Euler angles.
	var b := t.basis
	var v := t.origin
	return [v.x, v.y, v.z, b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z]


static func rigid(t: Transform3D) -> bool:
	return t.is_finite() and t.basis.is_conformal() and is_equal_approx(t.basis.determinant(), 1.0)


static func unpack(raw: Variant) -> Variant:
	if not raw is Array or raw.size() != 12:
		return null
	for v in raw:
		if (not v is float and not v is int) or not is_finite(v):
			return null
	var basis := Basis(Vector3(raw[3], raw[4], raw[5]), Vector3(raw[6], raw[7], raw[8]), Vector3(raw[9], raw[10], raw[11]))
	var t := Transform3D(basis, Vector3(raw[0], raw[1], raw[2]))
	return t if rigid(t) else null

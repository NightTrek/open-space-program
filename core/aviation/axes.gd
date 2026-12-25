extends RefCounted
## SIM-01. Use double-precision scalar components even on standard Godot.
## Local +X forward, +Y left, +Z up. Quaternions map body into local world.


static func dot(a: Array, b: Array) -> float:
	return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


static func cross(a: Array, b: Array) -> Array:
	return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2],
		a[0] * b[1] - a[1] * b[0]]


static func norm(a: Array) -> float:
	return sqrt(dot(a, a))


static func subtract(a: Array, b: Array) -> Array:
	return [a[0] - b[0], a[1] - b[1], a[2] - b[2]]


static func add(a: Array, b: Array, scale := 1.0) -> Array:
	return [a[0] + scale * b[0], a[1] + scale * b[1], a[2] + scale * b[2]]


static func accumulate(a: Array, b: Array) -> void:
	for i in 3:
		a[i] += b[i]


static func basis(q: Array) -> Array:
	var x: float = q[0]
	var y: float = q[1]
	var z: float = q[2]
	var w: float = q[3]
	return [[1 - 2 * (y * y + z * z), 2 * (x * y + w * z), 2 * (x * z - w * y)],
		[2 * (x * y - w * z), 1 - 2 * (x * x + z * z), 2 * (y * z + w * x)],
		[2 * (x * z + w * y), 2 * (y * z - w * x), 1 - 2 * (x * x + y * y)]]


static func body(axes: Array, world: Array) -> Array:
	return [dot(axes[0], world), dot(axes[1], world), dot(axes[2], world)]


static func world(axes: Array, local: Array) -> Array:
	return [axes[0][0] * local[0] + axes[1][0] * local[1] + axes[2][0] * local[2],
		axes[0][1] * local[0] + axes[1][1] * local[1] + axes[2][1] * local[2],
		axes[0][2] * local[0] + axes[1][2] * local[1] + axes[2][2] * local[2]]


static func attitude(axes: Array) -> Dictionary:
	return {"pitch_deg": rad_to_deg(asin(clampf(axes[0][2], -1, 1))),
		"bank_deg": rad_to_deg(atan2(axes[1][2], axes[2][2])),
		"heading_deg": fposmod(rad_to_deg(atan2(-axes[0][1], axes[0][0])), 360)}


static func integrate(q: Array, rates: Array, dt: float) -> Array:
	var speed := norm(rates)
	var half := speed * dt * 0.5
	var scale := sin(half) / speed if speed > 0 else dt * 0.5
	var x: float = rates[0] * scale
	var y: float = rates[1] * scale
	var z: float = rates[2] * scale
	var w := cos(half)
	var result := [q[3] * x + q[0] * w + q[1] * z - q[2] * y,
		q[3] * y + q[1] * w + q[2] * x - q[0] * z,
		q[3] * z + q[2] * w + q[0] * y - q[1] * x,
		q[3] * w - q[0] * x - q[1] * y - q[2] * z]
	var magnitude := sqrt(dot(result, result) + result[3] * result[3])
	for i in 4:
		result[i] /= magnitude
	return result

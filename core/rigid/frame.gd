extends RefCounted
## Godot's standard Vector3 stores floats. Keep world coordinates, momentum
## and quaternion products in Array scalar doubles, even on standard builds.
const ZERO := [0.0, 0.0, 0.0]
const IDENTITY := [0.0, 0.0, 0.0, 1.0]


static func number(v: Variant) -> bool:
	return (v is float or v is int) and is_finite(v)


static func whole(v: Variant) -> bool:
	return number(v) and v == int(v)


static func valid(v: Variant, n := 3) -> bool:
	if not v is Array or v.size() != n:
		return false
	for x in v:
		if not number(x):
			return false
	return true


static func vector(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


static func array(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


static func scale(a: Array, k: float) -> Array:
	return [a[0] * k, a[1] * k, a[2] * k]


static func add(a: Array, b: Array, k := 1.0) -> Array:
	return [a[0] + k * b[0], a[1] + k * b[1], a[2] + k * b[2]]


static func dot(a: Array, b: Array) -> float:
	return float(a[0]) * b[0] + float(a[1]) * b[1] + float(a[2]) * b[2]


static func norm(a: Array) -> float:
	return sqrt(dot(a, a))


static func cross(a: Array, b: Array) -> Array:
	return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]


static func conjugate(q: Array) -> Array:
	return [-q[0], -q[1], -q[2], q[3]]


static func unit(q: Array) -> Array:
	var inv := 1.0 / sqrt(dot(q, q) + q[3] * q[3])
	return [q[0] * inv, q[1] * inv, q[2] * inv, q[3] * inv]


static func quaternion(q: Quaternion) -> Array:
	return unit([q.x, q.y, q.z, q.w])


static func basis(q: Array) -> Basis:
	return Basis(Quaternion(q[0], q[1], q[2], q[3]))


static func rotate(q: Array, a: Array) -> Array:
	# t = 2 q.xyz × a. Evaluate the same two cross products in doubles
	# without allocating intermediate arrays in the midpoint iteration.
	var x: float = q[0]
	var y: float = q[1]
	var z: float = q[2]
	var w: float = q[3]
	var ax: float = a[0]
	var ay: float = a[1]
	var az: float = a[2]
	var tx := (y * az - z * ay) * 2.0
	var ty := (z * ax - x * az) * 2.0
	var tz := (x * ay - y * ax) * 2.0
	return [ax + w * tx + (y * tz - z * ty),
		ay + w * ty + (z * tx - x * tz),
		az + w * tz + (x * ty - y * tx)]


static func spin(q: Array, w: Array, dt: float) -> Array:
	# Keep both norms and the unnormalised product in binary64 locals.
	# Each midpoint needs only the final quaternion array.
	var wx: float = w[0]
	var wy: float = w[1]
	var wz: float = w[2]
	var omega := sqrt(wx * wx + wy * wy + wz * wz)
	if omega == 0.0:
		return q
	var h := 0.5 * dt * omega
	var k := sin(h) / omega
	var bx: float = wx * k
	var by: float = wy * k
	var bz: float = wz * k
	var d := cos(h)
	var x: float = q[0]
	var y: float = q[1]
	var z: float = q[2]
	var s: float = q[3]
	var ox := x * d + s * bx + (y * bz - z * by)
	var oy := y * d + s * by + (z * bx - x * bz)
	var oz := z * d + s * bz + (x * by - y * bx)
	var ow := s * d - (x * bx + y * by + z * bz)
	var inv := 1.0 / sqrt(ox * ox + oy * oy + oz * oz + ow * ow)
	return [ox * inv, oy * inv, oz * inv, ow * inv]


# Symmetric tensor order xx, yy, zz, xy, xz, yz.
static func apply(t: Array, a: Array) -> Array:
	return [t[0] * a[0] + t[3] * a[1] + t[4] * a[2],
		t[3] * a[0] + t[1] * a[1] + t[5] * a[2],
		t[4] * a[0] + t[5] * a[1] + t[2] * a[2]]


static func inverse(t: Array) -> Array:
	var u := [t[1] * t[2] - t[5] * t[5], t[0] * t[2] - t[4] * t[4],
		t[0] * t[1] - t[3] * t[3], t[4] * t[5] - t[2] * t[3],
		t[3] * t[5] - t[1] * t[4], t[3] * t[4] - t[0] * t[5]]
	var determinant: float = t[0] * u[0] + t[3] * u[3] + t[4] * u[4]
	if determinant <= 0.0 or not is_finite(determinant):
		return []
	for i in 6:
		u[i] /= determinant
	return u


# Advance body rates through angular momentum in inertial coordinates.
# A midpoint torque kick and exponential attitude update avoid per-tick
# damping. Recomputing body momentum captures the gyroscopic cross term.
static func turn(q: Array, w: Array, torque: Array, mass: Dictionary, dt: float, h0 := ZERO, h1 := ZERO) -> Array:
	if w == ZERO and torque == ZERO and h0 == h1:
		return [q, w, q]
	var l0 := rotate(q, add(apply(mass.tensor, w), h0))
	var mean := scale(add(h0, h1), 0.5)
	var half_dt := dt * 0.5
	# The three midpoint solves share this inverse inertia tensor. Keep
	# (body momentum + half kick) - wheel momentum in that order.
	var inertia: Array = mass.inverse
	var xx: float = inertia[0]
	var yy: float = inertia[1]
	var zz: float = inertia[2]
	var xy: float = inertia[3]
	var xz: float = inertia[4]
	var yz: float = inertia[5]
	var mid := spin(q, w, half_dt)
	var rate := w
	for i in 3:
		var body := rotate(conjugate(mid), l0)
		var x: float = body[0] + half_dt * torque[0] - mean[0]
		var y: float = body[1] + half_dt * torque[1] - mean[1]
		var z: float = body[2] + half_dt * torque[2] - mean[2]
		rate = [xx * x + xy * y + xz * z, xy * x + yy * y + yz * z, xz * x + yz * y + zz * z]
		mid = spin(q, rate, half_dt)
	var end := spin(q, rate, dt)
	var l1 := add(l0, rotate(mid, torque), dt)
	return [end, apply(mass.inverse, add(rotate(conjugate(end), l1), h1, -1.0)), mid]


# Exact Euler top solutions for principal spin and arbitrary nutation of
# a body of revolution. The second rotation cancels the spin component
# already included in inertial precession about angular momentum.
static func free_turn(q: Array, w: Array, tensor: Array, wheels: Array, dt: float) -> Array:
	var h := add(apply(tensor, w), wheels)
	if cross(w, h) == ZERO:
		return [spin(q, w, dt), w]
	if wheels != ZERO or tensor[3] != 0.0 or tensor[4] != 0.0 or tensor[5] != 0.0:
		return []
	for i in 3:
		var transverse: float = tensor[(i + 1) % 3]
		if transverse == tensor[(i + 2) % 3]:
			var axis := [0.0, 0.0, 0.0]
			axis[i] = (1.0 - tensor[i] / transverse) * w[i]
			var precess := spin(q, scale(h, 1.0 / transverse), dt)
			var body := spin(IDENTITY, axis, dt)
			return [spin(precess, axis, dt), rotate(conjugate(body), w)]
	return []

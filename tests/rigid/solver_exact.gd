extends SceneTree
## Differential checks against the ordered vector and contact equations.
## No timing target belongs in the deterministic simulation.
const Bench := preload("res://tools/bench_solver.gd")
const Reference := preload("res://tests/solver_performance.gd")
const Contact := Bench.Contact
const F := Bench.Frames
const Table := preload("res://core/rigid/inertia.gd")
const Layout := preload("res://core/rigid/layout.gd")
var checks := 0
var failed := 0


func check(id: String, ok: bool) -> void:
	failed += int(not ok)
	checks += 1
	print("CASE ", JSON.stringify({"id": "EXACT." + id, "ok": ok, "expected": true, "actual": ok, "tolerance": 0.0}))


# Keep the original decomposition into elementary rotations and vector sums.
# A changed rounding at any midpoint can become a different touchdown later.
static func spin(q: Array, w: Array, dt: float) -> Array:
	var rate := F.norm(w)
	if rate == 0.0:
		return q
	var h := 0.5 * dt * rate
	var a := F.scale(w, sin(h) / rate)
	var result := F.add(F.add(F.scale(q, cos(h)), a, q[3]), F.cross(q, a))
	result.append(q[3] * cos(h) - F.dot(q, a))
	return F.unit(result)


static func turn(q: Array, w: Array, torque: Array, m: Dictionary, dt: float, h0: Array, h1: Array) -> Array:
	if w == F.ZERO and torque == F.ZERO and h0 == h1:
		return [q, w, q]
	var l0 := F.rotate(q, F.add(F.apply(m.tensor, w), h0))
	var mean := F.scale(F.add(h0, h1), 0.5)
	var mid := spin(q, w, dt * 0.5)
	var rate := w
	for i in 3:
		var body := F.add(F.rotate(F.conjugate(mid), l0), torque, 0.5 * dt)
		rate = F.apply(m.inverse, F.add(body, mean, -1.0))
		mid = spin(q, rate, dt * 0.5)
	var end := spin(q, rate, dt)
	var l1 := F.add(l0, F.rotate(mid, torque), dt)
	return [end, F.apply(m.inverse, F.add(F.rotate(F.conjugate(end), l1), h1, -1.0)), mid]


func rotations() -> void:
	var tensor := [9.6, 11.1, 7.3, 0.67, -1.32, 0.04]
	var mass := {"tensor": tensor, "inverse": F.inverse(tensor)}
	for i in 32:
		var q := F.unit([0.1 * i, -0.07 * i, 0.11, 0.07 * (i - 4)])
		var w := [[0, 0, 0], [1e-14, -0.0, 0.0], [0.0, 0.02, -0.03], [10, -5, 3]]
		var rate: Array = w[i % w.size()]
		var dt: float = [1.0 / 120.0, 0.0, 0.000003, -0.015][(i / 4) % 4]
		var torque := [-0.71 * i, 1.1 * i, sin(i)] if i % 5 else F.ZERO
		var h0 := [3.0 * i, 0.3, -1.12]
		var h1 := h0 if i % 2 == 0 else [-4.3, 0.5, 1.79]
		var expected := turn(q, rate, torque, mass, dt, h0, h1)
		var actual := F.turn(q, rate, torque, mass, dt, h0, h1)
		check("rotation.%d" % i, var_to_bytes(expected) == var_to_bytes(actual))


# Independently construct each physical axis with the original vector and
# symmetric tensor arithmetic, without reading the packed coefficients.
static func axis(r: Vector3, n: Vector3, mass: Dictionary) -> Dictionary:
	var lever := r.cross(n)
	return {"n": n, "delta": n / mass.kg, "lever": lever,
		"turn": F.vector(F.apply(mass.inverse, F.array(lever)))}


# A point constraint with distinct spring, rolling and side responses. Resolve
# the normal first, then bound each friction multiplier by the new support.
static func kick(motion: Contact.Motion, axis: Dictionary, prior: float, target: float,
		lower: float, upper: float, kg: float, gamma := 0.0) -> float:
	var inverse: float = 1.0 / kg + axis.lever.dot(axis.turn)
	var speed: float = axis.n.dot(motion.v) + axis.lever.dot(motion.w)
	var accepted := clampf(prior + (target - speed - gamma * prior) / (inverse + gamma), lower, upper)
	motion.v += axis.delta * (accepted - prior)
	motion.w += axis.turn * (accepted - prior)
	return accepted


func suspension() -> void:
	var mass := {"kg": 101.25, "inverse": F.inverse([18.1, 11.2, 32.3, 0.0, -0.3, 0.85])}
	var gear := {"spring_n_m": 1000.0, "damper_ns_m": 80.0, "rolling_mu": 0.06,
		"brake_mu": 0.78, "lateral_mu": 0.63}
	var row := {"d": {"gear": gear}, "b": Basis(Vector3.RIGHT, 0.32)}
	for i in 24:
		var motion := Contact.Motion.new()
		motion.v = Vector3(sin(i), 0.3 * (i - 14), -float(i))
		motion.w = Vector3(0.1, i * 0.03, -0.07)
		var reference := Contact.Motion.new()
		reference.v = motion.v
		reference.w = motion.w
		var dt := (0.25 + float(i % 4)) / 120.0
		var brake := float(i % 3) * 0.5
		var controls := {"brake": brake}
		var b: float = gear.damper_ns_m + dt * gear.spring_n_m
		var gamma := 1.0 / (dt * b)
		var mu := lerpf(gear.rolling_mu, gear.brake_mu, brake)
		var contacts := Contact.Rows.new(mass)
		var axes := []
		var targets := []
		var values := []
		for j in 1 + i % 4:
			var r := Vector3(0.75 * cos(j), -0.8, 1.2 * sin(j))
			var gap := -0.01 * (j + 1)
			contacts.add(row, r, r, Vector3.UP, gap, controls, dt, false)
			var tangent := Vector3.UP.cross(row.b.y).normalized()
			axes.append({"normal": axis(r, Vector3.UP, mass), "across": axis(r, tangent, mass),
				"along": axis(r, tangent.cross(Vector3.UP), mass)})
			targets.append(-gap * gear.spring_n_m / b)
			values.append([0.0, 0.0, 0.0])
		for iteration in 10:
			for j in axes.size():
				var c: Dictionary = axes[j]
				var v: Array = values[j]
				v[0] = kick(reference, c.normal, v[0], targets[j], 0.0, INF, mass.kg, gamma)
				var side: float = gear.lateral_mu * v[0]
				var along: float = mu * v[0]
				v[1] = kick(reference, c.across, v[1], 0.0, -side, side, mass.kg)
				v[2] = kick(reference, c.along, v[2], 0.0, -along, along, mass.kg)
		contacts.iterate(motion)
		var received := []
		for j in contacts.points.size():
			var base := 3 * j
			received.append([contacts.impulse[base], contacts.impulse[base + 1], contacts.impulse[base + 2]])
		check("support.%d" % i, var_to_bytes(received) == var_to_bytes(values))
		check("contact.%d" % i, var_to_bytes([motion.v, motion.w]) == var_to_bytes([reference.v, reference.w]))


static func first_mismatch(table: Table, expected: PackedByteArray) -> int:
	for i in 96:
		if var_to_bytes(table.properties()) != expected:
			return i
	return -1


func inertia() -> void:
	check("empty", Table.new([]).properties().is_empty())
	var parts: Array[Layout.Inertia] = []
	var rows := {}
	for i in 103:
		var item := {"r": {"fuel_kg": 0.03 * i, "p_m": [cos(i), 0.1 * (i - 25), sin(i)]},
			"d": {"dry_kg": i + 0.01}, "unit": [3.3, 4.65, 5.9, -0.06, 0.001, 0.04]}
		parts.append(Layout.Inertia.new(item))
		rows[i] = item
		if i in [0, 1, 6, 16, 102]:
			var table := Table.new(parts)
			for pass_id in 3:
				item.r.fuel_kg *= 0.25
				var expected := var_to_bytes(Reference.reference_mass(rows))
				check("moments.%d.%d" % [i, pass_id], var_to_bytes(table.properties()) == expected)
				check("prebound.%d.%d" % [i, pass_id], var_to_bytes(Layout.measure(parts)) == expected)
				check("editor.%d.%d" % [i, pass_id], var_to_bytes(Bench.Assembly.properties(rows)) == expected)
	var live := Table.new(parts)
	var reference := var_to_bytes(Reference.reference_mass(rows))
	# Both readers own their scratch arrays. The immutable layout can be
	# sampled concurrently when no writer is changing the vehicle.
	var reader := Thread.new()
	var started := reader.start(first_mismatch.bind(live, reference)) == OK
	check("parallel.start", started)
	check("parallel.local", first_mismatch(live, reference) == -1)
	check("parallel.worker", started and reader.wait_to_finish() == -1)


func _initialize() -> void:
	inertia()
	rotations()
	suspension()
	print("DONE ", checks)
	quit(1 if failed else 0)

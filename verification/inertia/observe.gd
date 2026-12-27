extends SceneTree
## Record raw part data and the two public readouts. No tensor arithmetic here.
const Library := preload("res://core/drafting/library.gd")
const Plan := preload("res://core/drafting/plan.gd")
const Review := preload("res://core/drafting/review.gd")
const Runway := preload("res://core/flightline/runway.gd")
const Wire := preload("res://core/storage/wire.gd")


func _xyz(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


func _pair(test: String) -> Plan:
	var plan := Plan.new()
	if not plan.place("drum") or not plan.place("drum" if test == "twins" else "cask", 1):
		return null
	# Install exact origins through the blueprint reader. The cylinder's local
	# Y axis has three nonzero components in both of these orientations.
	var data := plan.snapshot()
	var points := [Vector3(-0.75, 2.25, 1.5), Vector3(1.25, -3.25, -1.0)]
	var angles := [Vector3(0.38, -0.26, 0.51), Vector3(-0.47, 0.43, -0.31)]
	if test == "rotated":
		angles[1] = Vector3(0.15, 0.73, -0.68)
	if test == "twins":
		points.fill(Vector3(-2, 0.5, -0.25))
		angles[1] = angles[0]
	for i in 2:
		var p: Vector3 = points[i]
		var b := Basis.from_euler(angles[i])
		if test == "translated":
			p += Vector3(8, -4, 2)
		if test == "reflected" or (test == "twins" and i == 1):
			# Mirror the assembly across YZ. Reflect local X as well so the
			# basis stays right handed without changing the cylinder.
			p.x *= -1.0
			b = Basis.FLIP_X * b * Basis.FLIP_X
		data.parts[i].pose = Plan.Joints.pack(Transform3D(b, p))
		data.parts[i].fill = {"empty": 0.0, "full": 1.0, "twins": 0.5}.get(test, [0.25, 0.75][i])
	return plan if plan.restore(data) else null


func _bench(plan: Plan) -> Dictionary:
	var design := plan.resolved()
	var parts := []
	for row in design.parts:
		var d := Plan.Catalog.get_part(row.part_id)
		var pose: Transform3D = row.transform
		var q := pose.basis.get_rotation_quaternion()
		parts.append({"id": row.id, "model": row.part_id, "dry": d.dry_kg,
			"capacity": d.fuel_kg, "fill": row.fill, "shape": d.shape, "size": _xyz(d.size_m),
			"p": _xyz(pose.origin), "axis": _xyz(pose.basis.y), "q": [q.x, q.y, q.z, q.w]})
	var review := Review.inspect(design)
	return {"parts": parts, "kg": review.mass_kg, "fuel": review.fuel_kg,
		"center": _xyz(review.com_m), "tensor": review.inertia}


func _bodies(line: Runway) -> Array:
	var result := []
	for body in line.pieces():
		var s: Dictionary = body.state
		var parts := []
		for row in s.parts:
			parts.append({"id": row.id, "model": row.part_id, "fuel": row.fuel_kg,
				"p": row.p_m, "q": row.q})
		result.append({"parts": parts, "tick": s.tick, "kg": s.mass_kg, "fuel": s.fuel_kg,
			"center": s.com_m, "tensor": s.inertia_kg_m2})
	return result.duplicate(true)


func _observe(test: String) -> Dictionary:
	var plan: Plan = Library.new().bench if test == "spire" else _pair(test)
	if not plan:
		return {}
	var line := Runway.new()
	var rows := {"bench": _bench(plan)}
	if not line.launch(plan.snapshot()):
		return {}
	rows.pad = _bodies(line)
	if test != "spire":
		return rows
	if not line.command("stage") or not line.command("throttle", 1.0) or not line.advance(1.0):
		return {}
	rows.burn = _bodies(line)
	if not line.command("stage"):
		return {}
	rows.cut = _bodies(line)
	var encoded := JSON.stringify(Wire.encode(line.snapshot()))
	var fresh := Runway.new()
	if not fresh.restore(Wire.decode(JSON.parse_string(encoded))):
		return {}
	rows.restored = _bodies(fresh)
	if not line.advance(0.5) or not fresh.advance(0.5):
		return {}
	rows.continued = _bodies(line)
	rows.resumed = _bodies(fresh)
	return rows


func _initialize() -> void:
	var data := {}
	for test in ["asymmetric", "rotated", "translated", "reflected", "twins", "empty", "full", "spire"]:
		data[test] = _observe(test)
		if data[test].is_empty():
			printerr("Could not prepare ", test)
			quit(1)
			return
	print("INERTIA ", JSON.stringify(data, "", true, true))
	quit()

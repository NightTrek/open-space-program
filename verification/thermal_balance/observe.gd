extends SceneTree
## Supply the geometry and material properties. Craft owns every thermal update.
const Craft = preload("res://core/rigid/craft.gd")
const END := 2400
const CUT := 73
var output: FileAccess


class Fixture:
	static func get_part(id: String) -> Dictionary:
		var child := id.begins_with("collar")
		var exposed := id.ends_with("_exposed")
		var specs := {"specific_heat_j_kg_k": 150.0 if child else 100.0,
			"conductivity_w_m_k": 240.0 if child else 120.0,
			"emissivity": 0.25 if exposed else 0.0}
		if child:
			specs.release_ns = 2.0
		elif exposed:
			specs.ablator_kg = 0.1
			specs.ablation_j_kg = 10000.0
		return {"id": id, "name": id, "shape": "box", "size_m": Vector3.ONE,
			"radius_m": 0.5, "length_m": 1.0, "dry_kg": 4.0 if child else 2.0,
			"temperature_k": 650.0, "fuel_kg": 0.0, "propellant": "", "engine": {},
			"gear": {}, "specs": specs, "surfaces": [], "aero": {"area_m2": 1.0, "cd": 0.0}}


func _wall(body: Craft, id: int) -> Dictionary:
	var reading := body.inspect(id, false)
	var result := {}
	for key in ["temperature_k", "capacity_j_k", "conducted_j", "absorbed_j", "radiated_j", "phase_j"]:
		result[key] = reading[key]
	return result


func _record(label: String, first: Craft, second: Craft) -> void:
	var row := {"case": label, "tick": first.state.tick, "hz": first.state.hz,
		"phase": first.state.partial_tick, "walls": [_wall(first, 1), _wall(second, 2)]}
	if label in ["mixed", "crossflow"]:
		row.speed_mps = first.state.speed_mps
		row.angular_rps = first.state.angular_rps
	output.store_line(JSON.stringify(row, "", false, true))


func _branches(original: Craft, resumed: Craft) -> bool:
	var checkpoint := original.snapshot()
	if not resumed.restore(checkpoint) or resumed.snapshot() != checkpoint:
		return false
	_record("resumed", resumed, resumed)
	if not resumed.advance_to_tick(END):
		return false
	_record("resumed", resumed, resumed)

	var parent := Craft.new(Fixture)
	if not parent.restore(checkpoint):
		return false
	var released := parent.stage()
	if released.size() != 1:
		return false
	var child: Craft = released[0]
	if parent.inspect(2) or child.inspect(1) or not child.state.parts[0].released:
		return false
	if parent.state.parts.size() != 1 or child.state.parts.size() != 1 or child.state.parts[0].parent != 0:
		return false
	_record("staged", parent, child)
	for tick in [CUT + 1, END]:
		if not parent.advance_to_tick(tick) or not child.advance_to_tick(tick):
			return false
		if parent.state.tick != tick or child.state.tick != tick:
			return false
		_record("staged", parent, child)
	return true


func _run(label: String, a: float, b: float, ticks: int) -> bool:
	var body := Craft.new(Fixture)
	var resumed := Craft.new(Fixture)
	var suffix := "_exposed" if label in ["mixed", "crossflow"] else ""
	var parts := [
		{"id": 1, "part_id": "block" + suffix, "parent": 0, "transform": Transform3D.IDENTITY},
		{"id": 2, "part_id": "collar" + suffix, "parent": 1, "transform": Transform3D(Basis.IDENTITY, Vector3.UP)}]
	var setup := {"analysis": true, "temperatures_k": {"1": a, "2": b}, "hz": 120,
		"position_m": [0.0, 1600100.0, 0.0],
		"environment": {"mu": 0.0, "density_kg_m3": 0.0, "pressure_pa": 0.0}}
	if label in ["mixed", "crossflow"]:
		setup.environment = {"mu": 0.0}
		setup.velocity_mps = [0.0, 1000.0, 0.0] if label == "mixed" else [1000.0, 0.0, 0.0]
	if not body.configure({"parts": parts}, setup):
		return false
	_record(label, body, body)
	for tick in range(1, ticks + 1):
		var checkpoint := label == "hot" and tick == CUT
		if not body.advance_to_tick(tick, 0.375 if checkpoint else 0.0):
			return false
		_record(label, body, body)
		if checkpoint and not _branches(body, resumed):
			return false
	return label != "hot" or resumed.state.analysis == body.state.analysis


func _initialize() -> void:
	output = FileAccess.open("res://observations.jsonl", FileAccess.WRITE)
	if not output:
		quit(1)
		return
	var cases := [["hot", 900.0, 300.0, END], ["reversed", 300.0, 900.0, END],
			["equal", 450.0, 450.0, 120], ["mixed", 900.0, 300.0, 12], ["crossflow", 900.0, 300.0, 12]]
	if "--crossflow" in OS.get_cmdline_user_args():
		cases = [cases.back()]
	for case in cases:
		if not _run(case[0], case[1], case[2], case[3]):
			printerr("Rigid body, staging or restore failed in ", case[0])
			quit(1)
			return
	output.close()
	quit()

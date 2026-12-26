extends SceneTree
## Only the initial states and observation ticks enter this disposable project.
const Craft := preload("res://core/rigid/craft.gd")
const Orbit := preload("res://core/rigid/orbit.gd")
const Plan := preload("res://core/drafting/plan.gd")
const Coast := preload("res://core/projection/coast.gd")


func _bits(x: float) -> String:
	var data := PackedByteArray()
	data.resize(8)
	data.encode_double(0, x)
	return data.hex_encode()


func _state(p: Array, v: Array) -> Dictionary:
	return {"p": p.map(_bits), "v": v.map(_bits)}


func _turns() -> Array:
	# Two exact phases in the mathematical problem. Pass the corresponding
	# binary64 times to the same elliptic solver used by the live craft.
	var result := []
	for fraction in [0.25, 1.0]:
		var pair := Orbit.ellipse([0.0, 1048576.0, 0.0], [0.0, 0.0, -2048.0],
			4398046511104.0, TAU * 512.0 * fraction)
		result.append(_state(pair[0], pair[1]))
	return result


func _quiet(craft: Craft, field: Dictionary, p: Array, v: Array) -> bool:
	var s := craft.state
	# Retaining the launch anchor excludes a silent mid-arc handoff to
	# active ticks. Reject the whole trial if its assumptions change.
	return craft.reference == null and s.environment == field and not s.secured \
		and s.contact_count == 0 and s.ground_n == 0.0 and s.thrust_n == 0.0 \
		and s.burned_kg == 0.0 and s.impulse_ns == 0.0 and s.density_kg_m3 == 0.0 \
		and s.aero_body_n == Orbit.F.ZERO and s.coast.get("tick") == 0 \
		and s.coast.get("p") == p and s.coast.get("v") == v


func _trial(design: Dictionary, data: Dictionary, field: Dictionary, hz: int) -> Dictionary:
	var p: Array = data.p.map(func(x: String): return x.hex_decode().decode_double(0))
	var v: Array = data.v.map(func(x: String): return x.hex_decode().decode_double(0))
	var craft := Craft.new()
	var path := Coast.new()
	if not craft.configure(design, {"position_m": p, "velocity_mps": v, "environment": field, "hz": hz}):
		return {}
	if not path.read(craft.state):
		return {}
	var samples := []
	for value in data.ticks:
		var tick := int(value)
		# Keep some unintegrated phase. The trajectory and reference both
		# use the solved tick, never the displayed fractional time.
		if not craft.advance_to_tick(tick, 0.375) or not _quiet(craft, field, p, v):
			return {}
		var s := craft.state
		if s.tick != tick or s.partial_tick != 0.375 or s.hz != hz:
			return {}
		var at := path.at(tick / float(hz))
		if at.is_empty():
			return {}
		var live := _state(s.position_m, s.velocity_mps)
		samples.append({"tick": tick, "craft": live, "energy": _bits(s.specific_energy),
			"map": _state(at.position_m, at.velocity_mps)})
		var copy := Craft.new()
		if not copy.restore(bytes_to_var(var_to_bytes(craft.snapshot()))):
			return {}
		var reopened := Coast.new()
		if not reopened.read(copy.state) or reopened.epoch_s != tick / float(hz) or copy.state.partial_tick != 0.375:
			return {}
		if _state(copy.state.position_m, copy.state.velocity_mps) != live:
			return {}
		craft = copy
	return {"kind": path.kind, "samples": samples}


func _step() -> Dictionary:
	# Isolate one finite kick-drift-kick with no other increments.
	var s := {"position_m": [1.0, 0.0, 0.0], "velocity_mps": [0.0, 2.0 / 3.0, 0.0],
		"environment": {"mu": 1.0}}
	Orbit.translate(s, Orbit.F.ZERO, Orbit.F.ZERO, 1.0)
	return _state(s.position_m, s.velocity_mps)


func _initialize() -> void:
	var result := {"turns": _turns()}
	if not OS.get_cmdline_user_args().has("turns"):
		var request: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://inputs.json"))
		var field := Orbit.environment({"mu": request.mu, "radius_m": request.radius_m,
			"surface": false, "pressure_pa": 0.0, "density_kg_m3": 0.0})
		var plan := Plan.new()
		if not plan.place("pod"):
			quit(1)
			return
		result.step = _step()
		result.trials = {}
		for key in request.trials:
			var trial := _trial(plan.resolved(), request.trials[key], field, int(request.hz))
			if not trial:
				printerr("No uninterrupted vacuum coast for ", key)
				quit(1)
				return
			result.trials[key] = trial
	var file := FileAccess.open("res://observations.json", FileAccess.WRITE)
	if not file:
		quit(1)
		return
	file.store_string(JSON.stringify(result))
	file.close()
	quit(0)

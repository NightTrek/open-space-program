extends SceneTree
## The first editor process stages physical vehicles. The second reads only
## the checkpoints and input definitions. Neither receives reference owners.
const Runway := preload("res://core/flightline/runway.gd")
const Plan := preload("res://core/drafting/plan.gd")
const Wire := preload("res://core/storage/wire.gd")


func _install(parts: Array) -> Dictionary:
	var plan := Plan.new()
	var ids := {0: 0}
	var slots := {0: 0}
	for row in parts:
		var options := {"fill": row.fill, "enabled": row.enabled, "stage": int(row.stage)}
		if row.port != "bottom":
			options.gap_m = 2.0
		if not plan.place(row.model, slots[row.parent.to_int()], row.port, options):
			return {}
		ids[plan.selected] = row.id.to_int()
		slots[row.id.to_int()] = plan.selected
	# Import high, non-monotone IDs through the real blueprint reader.
	# Reverse storage order so that no parent-first input is required.
	var design := plan.snapshot()
	design.selected = ids[design.selected]
	for part in design.parts:
		part.id = ids[part.id]
		part.parent = ids[part.parent]
		design.serial = maxi(design.serial, part.id + 1)
	design.parts.reverse()
	return design


func _bits(kg: float) -> String:
	var data := PackedByteArray()
	data.resize(8)
	data.encode_double(0, kg)
	return data.hex_encode()


func _ledger(bodies: Array) -> Array:
	var result := []
	for body in bodies:
		var s: Dictionary = body.state
		var rows := []
		for part in s.parts:
			rows.append({"id": part.id, "parent": part.parent, "model": part.part_id,
				"enabled": part.enabled, "released": part.released, "stage": part.stage,
				"fill": part.fill, "stock": _bits(part.fuel_kg)})
		result.append({"parts": rows, "fuel": _bits(s.fuel_kg), "tick": s.tick, "phase": s.partial_tick})
	return result


# Both broken records must still contain independently readable craft.
# Only the cross-body owner check can see the gap or duplicate.
func _damage(line: Runway, drop: bool) -> Dictionary:
	var before := var_to_bytes(line.snapshot())
	var raw := line.snapshot()
	var bodies: Array = raw.flights[0].bodies
	if drop:
		bodies[1].parts.pop_back()  # Oxygen tank 5 was under the inner collar.
	else:
		var copy: Dictionary = bodies[1].parts[0].duplicate(true)
		copy.parent = 3
		copy.released = false
		bodies[2].parts.append(copy)  # Dry collar 4 also remains with tank 3.
	var candidates := []
	for record in bodies:
		var craft := Runway.Craft.new()
		if not craft.restore(record):
			return {}
		candidates.append(craft)
	var accepted := line.restore(raw)
	return {"accepted": accepted, "unchanged": before == var_to_bytes(line.snapshot()),
		"bodies": _ledger(candidates)}


func _write(path: String, data: Variant) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return false
	file.store_string(JSON.stringify(data, "", true, true))
	file.close()
	return true


func _read(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _launch(name: String, parts: Array, path: String) -> Dictionary:
	var line := Runway.new()
	if not line.launch(_install(parts)):
		return {}
	var out := {"start": _ledger(line.pieces())}
	if name == "powered":
		if not line.command("stage") or not line.command("throttle", 0.8):
			return {}
		out.ignition = _ledger(line.pieces())
		if not line.advance(0.53125):
			return {}
	out.before = _ledger(line.pieces())
	if not line.command("stage") or not line.select(0, 1):
		return {}
	out.cut = _ledger(line.pieces())
	if not _write(path, Wire.encode(line.snapshot())):
		return {}
	if name == "five":
		out.drop = _damage(line, true)
		out.copy = _damage(line, false)
	return out


func _resume(name: String, path: String) -> Dictionary:
	var line := Runway.new()
	if not line.restore(Wire.decode(_read(path))):
		return {}
	var out := {"focus": line.focus, "restored": _ledger(line.pieces())}
	if name == "powered":
		if not line.command("stage"):
			return {}
		out.second = _ledger(line.pieces())
		var again := Runway.new()
		if not _write(path, Wire.encode(line.snapshot())) or not again.restore(Wire.decode(_read(path))):
			return {}
		out.again = _ledger(again.pieces())
	return out


func _initialize() -> void:
	var resume := OS.get_cmdline_user_args()[0] == "resume"
	var input: Dictionary = _read("res://trials.json")
	var output := {}
	for name in input:
		var path := "res://flight-%d.json" % output.size()
		var result := _resume(name, path) if resume else _launch(name, input[name], path)
		if result.is_empty():
			printerr("No staging observation for ", name)
			quit(1)
			return
		output[name] = result
	quit(0 if _write("res://resume.json" if resume else "res://launch.json", output) else 1)

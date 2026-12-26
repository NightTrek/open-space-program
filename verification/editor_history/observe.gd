extends SceneTree
## Drive the public editor API. Each trace starts with an empty plan.
const Plan = preload("res://core/drafting/plan.gd")
const Library = preload("res://core/drafting/library.gd")
var plan: Plan
var saved: Dictionary


func _command(action: String) -> bool:
	var parts: Array = plan.snapshot().parts
	match action:
		"root":
			return plan.place("swift_cockpit")
		"child":
			return plan.place("swift_fuselage", parts[0].id)
		"bad_socket":
			return plan.place("swift_fuselage", parts[0].id, "missing")
		"cycle":
			return plan.reattach(parts[0].id, parts[1].id, "top")
		"trim":
			var full: bool = parts[1].enabled
			return plan.edit(parts[1].id, {"fill": 0.25 if full else 1.0,
				"stage": 2 if full else 0, "enabled": not full})
		"reverse":
			var port := "top" if parts[1].port == "bottom" else "bottom"
			return plan.reattach(parts[1].id, parts[0].id, port)
		"select_root":
			return plan.select(parts[0].id)
		"select_child":
			return plan.select(parts[1].id)
		"remove_root":
			return plan.remove(parts[0].id)
		"remove_child":
			return plan.remove(parts[1].id)
		"undo":
			return plan.undo()
		"redo":
			return plan.redo()
		"switch":
			plan.switch_bay()
			return true
		"reload", "damaged":
			var raw := plan.snapshot()
			if action == "damaged":
				raw.selected = raw.serial
			return plan.restore(JSON.parse_string(JSON.stringify(raw)))
		"save":
			var store := Library.new()
			store.bench = plan
			saved = JSON.parse_string(JSON.stringify(store.snapshot()))
			return true
		"load":
			var store := Library.new()
			if not store.restore(saved):
				return false
			plan = store.bench
			return true
		"visit":
			var store := Library.new()
			store.bench = plan
			var original := plan.bay
			var other := "horizontal" if original == "vertical" else "vertical"
			if not store.visit_bay(other) or store.bench.bay != other:
				return false
			if store.bench.can_undo() or store.bench.can_redo() or not store.visit_bay(original):
				return false
			plan = store.bench
			return true
	push_error("Unknown editor action")
	return false


func _walk(back: bool, bound: int) -> Array:
	# Drain a direction including its rejected end step. A broken editor
	# that invents history must fail the probe instead of looping forever.
	var frames := []
	for i in bound + 1:
		var before := plan.snapshot()
		var available := plan.can_undo() if back else plan.can_redo()
		var moved := plan.undo() if back else plan.redo()
		if available != moved:
			return ["Availability disagrees with movement"]
		if not moved:
			return frames if before == plan.snapshot() else ["Rejected movement changed the plan"]
		frames.append(plan.snapshot())
	return ["More frames than commands"]


func _observe(commands: Array) -> Dictionary:
	plan = Plan.new()
	saved = {}
	var accepted := false
	for command in commands:
		accepted = _command(command)
	var row := {"accepted": accepted, "current": plan.snapshot(),
		"can_undo": plan.can_undo(), "can_redo": plan.can_redo()}
	row.backward = _walk(true, commands.size())
	row.forward = _walk(false, commands.size())
	return row


func _initialize() -> void:
	var probes = JSON.parse_string(FileAccess.get_file_as_string("res://paths.json"))
	if not probes is Array or probes.is_empty():
		quit(1)
		return
	var output := FileAccess.open("res://observations.jsonl", FileAccess.WRITE)
	if not output:
		quit(1)
		return
	for commands in probes:
		output.store_line(JSON.stringify(_observe(commands), "", false, true))
	output.close()
	quit()

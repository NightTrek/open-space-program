extends SceneTree
## Exercise the same selected-body commands as the live flight deck.
const Line := preload("res://core/flightline/runway.gd")
const Library := preload("res://core/drafting/library.gd")
const SOURCE := "res://client/sandbox/flight_stages/sequence.gd"
const KITE := {"id": 4, "name": "Kite", "release": false}
const FALLOW := {"id": 5, "name": "Fallow 160", "release": true}
const TOWLINE := {"id": 7, "name": "Towline", "release": false}

var sequence
var checks := 0
var failed := false


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	checks += 1
	failed = failed or not ok
	print("CASE ", JSON.stringify({"id": "STAGES." + id, "ok": ok, "actual": actual, "expected": expected}))


func _group(stage: int, events: Array) -> Dictionary:
	return {"stage": stage, "events": events}


# Observe new ignitions on both sides of every cut. The order of newly
# emitted bodies gives the actual release order, even for nested cuts.
func _fire(line: Line) -> Dictionary:
	var stage: int = line.active().state.stage
	var lit := {}
	for part in line.active().state.parts:
		if part.lit:
			lit[part.id] = true
	var first := line.pieces().size()
	if not line.command("stage"):
		return {}
	var starts := []
	var joints := []
	for body in [line.active()] + line.pieces().slice(first):
		for part in body.state.parts:
			var model := Library.Plan.Catalog.get_part(part.part_id)
			if part.lit and not lit.has(part.id):
				starts.append({"id": part.id, "name": model.name, "release": false})
			if body != line.active() and part.parent == 0 and part.released:
				joints.append({"id": part.id, "name": model.name, "release": true})
	starts.sort_custom(func(a, b): return a.id < b.id)
	return _group(stage, starts + joints)


func _walk(label: String, line: Line, expected: Array) -> void:
	for index in expected.size() + 1:
		var key := "%s.%d" % [label, index]
		var craft = line.active()
		var before := var_to_bytes([line.snapshot(), craft.state])
		var forecast = sequence.groups(craft) if sequence else null
		check(key + ".remaining", forecast, expected.slice(index))
		check(key + ".unchanged", var_to_bytes([line.snapshot(), craft.state]) == before, true)
		if index < expected.size():
			check(key + ".command", _fire(line), expected[index])
		else:
			check(key + ".spent", [craft.state.stage, line.command("stage")], [-1, false])


func _spire() -> void:
	var line := Line.new()
	var plan := Library.new().bench
	check("spire.launch", line.launch(plan.snapshot()), true)
	_walk("spire", line, [_group(0, [TOWLINE]), _group(1, [KITE, FALLOW])])
	check("spent.follow", line.select(0, 1), true)
	_walk("spent", line, [])

	line = Line.new()
	check("outgoing.launch", plan.edit(5, {"stage": 0}) and line.launch(plan.snapshot()), true)
	_walk("outgoing", line, [_group(0, [TOWLINE, FALLOW]), _group(1, [KITE])])

	line = Line.new()
	check("delayed.launch", plan.edit(5, {"stage": 1}) and plan.edit(7, {"stage": 9})
		and line.launch(plan.snapshot()), true)
	_walk("delayed", line, [_group(1, [KITE, FALLOW])])
	check("detached.follow", line.select(0, 1), true)
	_walk("detached", line, [_group(9, [TOWLINE])])
	check("primary.follow", line.select(0), true)
	_walk("primary", line, [])


func _nested() -> void:
	var line := Line.new()
	var plan := Library.new().bench
	var inner := {"id": 8, "name": "Fallow 160", "release": true}
	var motor := {"id": 9, "name": "Towline", "release": false}
	var side := {"id": 10, "name": "Fallow 160", "release": true}
	check("nested.launch", plan.edit(4, {"stage": 2}) and plan.edit(5, {"stage": 12})
		and plan.edit(7, {"stage": 12}) and plan.place("split_160", 7, "bottom", {"stage": 12})
		and plan.place("towline", 8, "bottom", {"stage": 12})
		and plan.place("split_160", 4, "starboard", {"stage": 12}) and line.launch(plan.snapshot()), true)
	# Deliberately disturb the disposable input to catch in-place sorting.
	line.active().state.parts.reverse()
	_walk("nested", line, [_group(2, [KITE]), _group(12, [TOWLINE, motor, inner, FALLOW, side])])

	# The outer cut happens first. Even the inner cut belongs to another body.
	line = Line.new()
	check("outer.launch", plan.edit(4, {"enabled": false}) and plan.edit(5, {"stage": 1})
		and plan.edit(7, {"stage": 2}) and plan.edit(9, {"stage": 9}) and line.launch(plan.snapshot()), true)
	_walk("outer", line, [_group(1, [FALLOW]), _group(12, [side])])
	check("inner.follow", line.select(0, 1), true)
	_walk("inner", line, [_group(2, [TOWLINE]), _group(9, [motor]), _group(12, [inner])])


func _identity() -> void:
	# A replacement joint was installed after its children. Its ID cannot
	# make a round trip through a floating-point representation.
	const JOINT := (1 << 53) + 1
	var plan := Library.new().bench.snapshot()
	for part in plan.parts:
		if part.id == 5:
			part.id = JOINT
		if part.parent == 5:
			part.parent = JOINT
		if part.id == 7:
			part.stage = 9
	plan.serial = JOINT + 1
	var line := Line.new()
	check("identity.launch", line.launch(plan), true)
	_walk("identity", line, [_group(1, [KITE, {"id": JOINT, "name": "Fallow 160", "release": true}])])


func _disabled() -> void:
	var line := Line.new()
	var plan := Library.new().bench
	# An empty tank and a disabled joint still carry a stageable motor.
	# The parachute and the Haven docking port have separate controls.
	check("disabled.launch", plan.edit(4, {"enabled": false}) and plan.edit(5, {"enabled": false})
		and plan.edit(6, {"fill": 0.0}) and plan.edit(7, {"stage": 9})
		and plan.place("haven_125", 2, "top") and line.launch(plan.snapshot()) and line.command("parachute"), true)
	_walk("disabled", line, [_group(9, [TOWLINE])])


func _initialize() -> void:
	if ResourceLoader.exists(SOURCE):
		sequence = load(SOURCE)
	check("available", sequence != null, true)
	_spire()
	_nested()
	_identity()
	_disabled()
	print("DONE ", checks)
	quit(1 if failed else 0)

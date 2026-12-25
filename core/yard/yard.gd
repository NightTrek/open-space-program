extends RefCounted

# Editable yard/1 and yard/2 blueprints. Flight consumes the resolved SI fields, never
# the catalogue itself. Changes to reference data need a new schema revision.
const SCHEMA := "yard/1"
const GRAVITY := 9.375
const POD_KG := 700
const CHUTE_M2 := 400
const Catalogue = preload("res://core/yard/catalogue.gd")
const Assembly = preload("res://core/structures/assembly.gd")
const Fittings = preload("res://core/structures/fittings.gd")
const ENGINES := Catalogue.ENGINES
const TANKS := Catalogue.TANKS
const CARGO := {
	"empty": {"name": "Empty pod", "kg": 0},
	"filters": {"name": "Filters", "kg": 200},
	"survey": {"name": "Survey array", "kg": 500},
	"relay": {"name": "Relay kit", "kg": 1400},
}

var draft := default_design()
var selected := 0
var selected_mount := 0
var mount_error := ""
var _past: Array = []
var _future: Array = []


static func make_stage(serial: int, engine_id: String, tank_id: String) -> Dictionary:
	var engine: Dictionary = ENGINES[engine_id]
	var tank: Dictionary = TANKS[tank_id]
	return {
		"serial": serial, "engine_id": engine_id, "tank_id": tank_id,
		"dry_kg": engine.kg + tank.kg, "fuel_kg": tank.fuel_kg,
		"thrust_n": engine.thrust_n, "exhaust_mps": engine.exhaust_mps,
		"area_m2": tank.area_m2,
	}


static func preset(index: int) -> Dictionary:
	var d := {"schema": SCHEMA, "name": "Kestrel", "payload_kg": POD_KG,
		"parachute_area_m2": CHUTE_M2, "cargo_id": "empty", "stages": []}
	if index == 2:
		d.name = "Untitled"
		return d
	d.stages = [make_stage(1, "towline", "cask"), make_stage(2, "kite", "drum")]
	d.cargo_id = "filters"
	if index == 1:
		d.name = "Petrel"
		d.stages.append(make_stage(3, "wren", "flask"))
		d.cargo_id = "survey"
	d.payload_kg = POD_KG + CARGO[d.cargo_id].kg
	return d


static func default_design() -> Dictionary:
	return preset(0)


# JSON decodes numbers as floats. Reject unrelated types before doing a
# comparison, since GDScript reports cross-type comparisons as runtime errors.
static func _matches(value: Variant, expected: Variant) -> bool:
	if expected is String:
		return value is String and value == expected
	return (value is float or value is int) and value == expected


# An empty stack is a valid draft. Unknown parts stay out of the editor so a
# restored revision cannot silently change its mass, thrust or part identities.
static func valid(data: Variant) -> bool:
	if not data is Dictionary or data.get("schema") not in [SCHEMA, Assembly.SCHEMA] or not data.get("name") is String:
		return false
	if not data.get("stages") is Array or not CARGO.has(data.get("cargo_id")):
		return false
	if not _matches(data.get("payload_kg"), POD_KG + CARGO[data.cargo_id].kg):
		return false
	if not _matches(data.get("parachute_area_m2"), CHUTE_M2):
		return false
	var seen := {}
	var mounts := {}
	var links := {}
	for stage in data.stages:
		if not stage is Dictionary or not ENGINES.has(stage.get("engine_id")) or not TANKS.has(stage.get("tank_id")):
			return false
		var serial: Variant = stage.get("serial")
		if not (serial is int or serial is float) or not is_finite(serial) or int(serial) != serial or seen.has(int(serial)):
			return false
		seen[int(serial)] = true
		if data.schema == Assembly.SCHEMA:
			if not Assembly.valid_stage(stage, mounts, links):
				return false
			continue
		if stage.has("attachments") or stage.has("wet_kg"):
			return false
		var expected := make_stage(int(serial), stage.engine_id, stage.tank_id)
		for field in expected:
			if not _matches(stage.get(field), expected[field]):
				return false
	return true


# Stage k must carry the payload and every later stage. Sum from the nose
# down so a dropped tank never contributes to a subsequent burn.
static func stats(design: Dictionary) -> Dictionary:
	var wet: float = design.payload_kg
	var fuel := 0.0
	var dv := 0.0
	var rows := []
	rows.resize(design.stages.size())
	for i in range(rows.size() - 1, -1, -1):
		var stage: Dictionary = design.stages[i]
		var empty: float = wet + stage.dry_kg
		wet = empty + stage.fuel_kg
		var increment: float = stage.exhaust_mps * log(wet / empty)
		rows[i] = {"ignition_kg": wet, "burnout_kg": empty, "delta_v_mps": increment,
			"twr": stage.thrust_n / (wet * GRAVITY),
			"burn_s": float(stage.exhaust_mps) * stage.fuel_kg / stage.thrust_n}
		fuel += stage.fuel_kg
		dv += increment
	return {"wet_kg": wet, "dry_kg": wet - fuel, "fuel_kg": fuel, "delta_v_mps": dv,
		"twr": rows[0].twr if not rows.is_empty() else 0.0, "stages": rows}


func load_design(data: Dictionary) -> bool:
	if not valid(data):
		return false
	draft = data.duplicate(true)
	selected_mount = 0
	mount_error = ""
	selected = -1 if draft.stages.is_empty() else 0
	_past.clear()
	_future.clear()
	return true


func can_edit(action: String) -> bool:
	match action:
		"Undo": return not _past.is_empty()
		"Redo": return not _future.is_empty()
		"Earlier": return selected > 0
		"Later": return selected >= 0 and selected + 1 < draft.stages.size()
		"NextEngine", "PrevEngine", "NextTank", "PrevTank", "RemoveStage":
			return selected >= 0
		"NextPayload", "PrevPayload", "AddStage", "Preset0", "Preset1", "Blank", "Rename":
			return true
	return false


func _snapshot() -> Array:
	return [draft.duplicate(true), selected, selected_mount]


func _restore(snapshot: Array) -> void:
	draft = snapshot[0]
	selected = snapshot[1]
	selected_mount = snapshot[2]


func _next_stage() -> Dictionary:
	var serial := 1
	for stage in draft.stages:
		serial = maxi(serial, int(stage.serial) + 1)
	if selected < 0:
		return make_stage(serial, "towline", "cask")
	if selected == 0:
		return make_stage(serial, "kite", "drum")
	return make_stage(serial, "wren", "flask")


static func _cycle(catalogue: Dictionary, key: String, action: String) -> String:
	var keys := catalogue.keys()
	var direction := 1 if action.begins_with("Next") else -1
	return keys[posmod(keys.find(key) + direction, keys.size())]


# A transaction includes the selected serial's position, so undo of a move
# or removal restores the same part in the inspector.
func edit(action: String, value := "") -> bool:
	if not can_edit(action):
		return false
	if action == "Undo":
		_future.append(_snapshot())
		_restore(_past.pop_back())
		return true
	if action == "Redo":
		_past.append(_snapshot())
		_restore(_future.pop_back())
		return true
	var before := _snapshot()
	var stages: Array = draft.stages
	match action:
		"Preset0", "Preset1", "Blank":
			draft = preset(["Preset0", "Preset1", "Blank"].find(action))
			selected = -1 if draft.stages.is_empty() else 0
		"Rename":
			draft.name = value.strip_edges()
		"NextPayload", "PrevPayload":
			draft.cargo_id = _cycle(CARGO, draft.cargo_id, action)
			draft.payload_kg = POD_KG + CARGO[draft.cargo_id].kg
		"AddStage":
			stages.insert(selected + 1, _next_stage())
			selected += 1
		"RemoveStage":
			stages.remove_at(selected)
			selected = mini(selected, stages.size() - 1)
		"Earlier", "Later":
			var moving: Dictionary = stages.pop_at(selected)
			selected += 1 if action == "Later" else -1
			stages.insert(selected, moving)
		"NextTank", "PrevTank", "NextEngine", "PrevEngine":
			var current: Dictionary = stages[selected]
			var engine_id: String = current.engine_id
			var tank_id: String = current.tank_id
			if action.ends_with("Tank"):
				tank_id = _cycle(TANKS, tank_id, action)
			else:
				engine_id = _cycle(ENGINES, engine_id, action)
			current.merge(make_stage(int(current.serial), engine_id, tank_id), true)
	if draft.schema == Assembly.SCHEMA and action in ["AddStage", "NextTank", "PrevTank", "NextEngine", "PrevEngine"]:
		draft.stages[selected] = Assembly.resolve(draft.stages[selected])
	if draft == before[0]:
		return false
	if action in ["AddStage", "RemoveStage", "Blank", "Preset0", "Preset1"]:
		selected_mount = 0
	_past.append(before)
	_future.clear()
	return true


func preview_mount(spec: Dictionary) -> Dictionary:
	return Fittings.mount(draft, selected, spec)


func preview_alter(id: int, patch: Dictionary) -> Dictionary:
	return Fittings.modify(draft, id, "edit", patch)


func _apply(proposal: Dictionary) -> bool:
	mount_error = proposal.reason
	if not proposal.ok:
		return false
	if not valid(proposal.draft):
		mount_error = "The fitting data could not be resolved."
		return false
	if draft == proposal.draft:
		return false
	_past.append(_snapshot())
	_future.clear()
	draft = proposal.draft
	selected = proposal.stage
	selected_mount = proposal.id
	return true


func mount(spec: Dictionary) -> bool:
	return _apply(preview_mount(spec))


func alter_mount(id: int, patch: Dictionary) -> bool:
	return _apply(preview_alter(id, patch))


func unlink_mount(id: int) -> bool:
	return _apply(Fittings.modify(draft, id, "unlink"))


func remove_mount(id: int) -> bool:
	return _apply(Fittings.modify(draft, id, "remove"))


func select_mount(id: int) -> bool:
	for i in draft.stages.size():
		for p in draft.stages[i].get("attachments", []):
			if p.id == id:
				selected = i
				selected_mount = id
				return true
	return false

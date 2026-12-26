extends "res://tests/docking_day.gd"
## Fly a workshop design, put two more vehicles into orbit and steer
## one through three fresh sessions using the controls a player sees.
const DIAL := "Range/Pointing/"
const POWER := "Range/Power/"
const F = Line.Craft.F
const Wire = preload("res://core/storage/wire.gd")
const RECEIPT := "user://attitude-test.receipt"
var instrument


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "POINTING." + id, "ok": ok, "actual": actual, "expected": expected}))


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://attitude-test.json"
	root.add_child(app)
	await process_frame
	var phase := OS.get_cmdline_user_args()
	if phase.has("steer_target"):
		await _target()
	elif phase.has("steer_end"):
		await _manual()
	else:
		await _begin()
	print("DONE ", count)
	quit(1 if failed else 0)


func _save(tag: String) -> void:
	await click("Nav/Save")
	check(tag + ".file", FileAccess.file_exists(app.slot + ".workshop"), true)
	var receipt := FileAccess.open(RECEIPT, FileAccess.WRITE)
	receipt.store_string(JSON.stringify(Wire.encode(line.snapshot())))
	receipt.close()


func _resume(tag: String) -> bool:
	if not await _restore(tag):
		return false
	var expected: Variant = Wire.decode(JSON.parse_string(FileAccess.get_file_as_string(RECEIPT)))
	check(tag + ".match", line.snapshot() == expected, true)
	check(tag + ".manual", app.get_node(POWER + "Guide").text, "Take manual control")
	await press(KEY_T)
	instrument = app.get_node_or_null(DIAL)
	check(tag + ".pilot", instrument != null and instrument.visible, true)
	return instrument != null and instrument.visible


func _seconds(value: String) -> void:
	await text_in(DIAL + "Interval", value)
	await click(DIAL + "Advance")
	while deck.busy():
		await process_frame
	await process_frame


# Compare the displayed angle to the real nose and measured sightline
# without using the target solver, matrix decomposition or control error.
func _check_angle(tag: String, axis: Array) -> void:
	var nose := F.rotate(line.active().state.attitude_q, [0.0, 1.0, 0.0])
	var angle := rad_to_deg(atan2(F.norm(F.cross(nose, axis)), F.dot(nose, axis)))
	check(tag + ".display", instrument.get_node("Angle").text, "%.2f°" % angle)


func _towards_receiver() -> Array:
	return F.add(line.flights[2].bodies[0].state.position_m, line.active().state.position_m, -1.0)


func _begin() -> void:
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	check("new.button", app.has_node("Range/Attitude/Steering"), true)
	if failed:
		return
	await click("Range/Flights")
	await click("Range/Report/Rehearse")
	await click(FORM + "Confirm")
	check("new.pair", line.berth_ids(), [2, 3])
	await click(PILOT + "Return")
	await press(KEY_T)
	check("new.pair_name", app.get_node(DIAL + "Owner").text, "Docking control")
	check("new.pair_transfer", app.get_node(DIAL + "Hint").text.contains("replaces"), true)
	await press(KEY_T)
	check("new.inspect_only", line.berth_ids(), [2, 3])
	await click("Range/Flights")
	await click("Range/Report/End")
	check("new.free", line.berthing() == null, true)
	check("new.selected", line.flights[line.selected].id, 2)
	var fresh := line.snapshot()
	await click("Range/Attitude/Steering")
	instrument = app.get_node_or_null(DIAL)
	check("new.open", instrument != null and instrument.visible, true)
	if failed:
		return
	check("new.exclusive", not deck.sky.visible and not deck.chart.visible, true)
	await press(KEY_Z)
	await press(KEY_M)
	await click(DIAL + "Retrograde")
	await click(DIAL + "Jets")
	await text_in(DIAL + "RollOffset", "21.5")
	check("new.passive", line.snapshot() == fresh, true)
	check("new.preview", instrument.get_node("Draft").text, "PREVIEW")
	var initial: float = instrument.reading.pointing_deg
	_check_angle("initial", F.scale(line.active().state.velocity_mps, -1.0))
	check("new.offset", initial > 10.0, true)
	await click(DIAL + "Engage")
	check("new.heading", line.attitude().mode, "retrograde")
	check("new.live", instrument.get_node("Draft").text, "ACTIVE")
	check("new.cost", line.active().state.burned_kg, 0.0)
	check("new.roll", line.attitude().snapshot().roll_deg, 21.5)
	check("new.jets", line.attitude().snapshot().jets, true)
	await _seconds("0.41")
	var s: Dictionary = line.active().state
	check("new.time", line.clock_s, 0.41)
	check("new.paying", s.burned_kg > 0.0, true)
	_check_angle("first", F.scale(s.velocity_mps, -1.0))
	check("new.meter", s.burned_kg, instrument.reading.used_kg)
	check("new.spinning", Line.Craft.F.norm(s.angular_rps) > 0.0, true)
	check("new.reducing", instrument.reading.pointing_deg < initial, true)
	check("new.receiver", line.flights[2].bodies[0].state.burned_kg, 0.0)
	print("FLIGHT initial=%.8f first=%.8f fuel=%.10f" % [initial, instrument.reading.pointing_deg, s.burned_kg])
	await inspect("aim_current")
	await press(KEY_T)
	check("new.closed", not instrument.visible and deck.sky.visible, true)
	check("new.latch", not app.get_node(POWER + "Target").editable, true)
	await _save("new")


func _target() -> void:
	if not await _resume("turn"):
		return
	check("turn.mode", instrument.selected, "retrograde")
	check("turn.roll", instrument.get_node("RollOffset").text.to_float(), 21.5)
	check("turn.running", instrument.get_node("Draft").text, "ACTIVE")
	var prior: float = line.active().state.burned_kg
	await click(DIAL + "Target")
	var listing: OptionButton = app.get_node(DIAL + "Companion")
	check("turn.choices", listing.item_count, 2)
	await click(DIAL + "Companion")
	var menu := listing.get_popup()
	check("turn.open", menu.visible, true)
	if not menu.visible:
		return
	for i in menu.item_count:
		if menu.get_focused_item() == 1:
			break
		await press(KEY_DOWN)
	await press(KEY_ENTER)
	check("turn.close", not menu.visible, true)
	check("turn.number", instrument.target_id, 3)
	check("turn.pending", line.attitude().mode, "retrograde")
	await click(DIAL + "RollLock")
	await click(DIAL + "Engage")
	check("turn.aim", line.attitude().target_id, 3)
	check("turn.free_roll", line.attitude().snapshot().roll_lock, false)
	check("turn.kept_jet", line.attitude().snapshot().jets, true)
	var angle: float = instrument.reading.pointing_deg
	_check_angle("receiver", _towards_receiver())
	await _seconds("8.125")
	var consumed: float = line.active().state.burned_kg - prior
	var residual: float = instrument.reading.pointing_deg
	print("FLIGHT target=%.9f final=%.9f used=%.9f clock=%.9f" % [angle, residual, consumed, line.clock_s])
	_check_angle("tracking", _towards_receiver())
	check("turn.cost", consumed > 0.0, true)
	check("turn.meter", instrument.reading.used_kg, consumed)
	check("turn.correct", residual < angle, true)
	check("turn.paid", line.flights[2].bodies[0].state.burned_kg, 0.0)
	check("turn.sight", instrument.reading.target_id, 3)
	check("turn.physics", line.clock_s, 8.535)
	await inspect("aim_target")
	await _save("turn")


func _manual() -> void:
	if not await _resume("track"):
		return
	check("track.live", instrument.selected, "target")
	check("track.picker", instrument.get_node("Companion").selected, 1)
	_check_angle("resumed", _towards_receiver())
	check("track.own", line.attitude().target_id, 3)
	await _seconds("0.5")
	check("track.heading", instrument.reading.target_id, 3)
	await click(DIAL + "Return")
	check("track.deck", deck.sky.visible, true)
	await press(KEY_H)
	check("track.departure", deck.get_node("Departure").visible, true)
	check("track.status", deck.get_node("Departure/Status").text, "Track flight 03")
	check("track.manual_offered", deck.get_node("Departure/Manual").disabled, false)
	check("track.warn", deck.get_node("Departure/Notice").text.contains("steering"), true)
	await press(KEY_H)
	check("track.unchanged", line.attitude().target_id, 3)
	await click(POWER + "Guide")
	check("track.override", line.attitude().active(), false)
	check("track.input", app.get_node(POWER + "Target").editable, true)
	check("track.cleared", app.get_node(POWER + "Guide").text, "Guide to orbit")
	await press(KEY_T)
	check("track.new", instrument.get_node("Draft").text, "PREVIEW")
	await click(DIAL + "Hold")
	await click(DIAL + "Engage")
	check("track.hold", line.attitude().mode, "hold")
	await text_in(DIAL + "Damping", "35")
	await click(DIAL + "Damp")
	check("track.apply_damp", line.attitude().active(), false)
	check("track.damp", line.active().state.controls.damping, 0.35)
	await press(KEY_ESCAPE)
	check("track.closed", deck.sky.visible, true)
	await click("Nav/Save")
	var current := line.snapshot()
	await click("Nav/Restore")
	check("track.final", app.session.line.snapshot() == current, true)

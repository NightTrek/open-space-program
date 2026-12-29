extends "res://tests/burn_day.gd"
## The first click after a coast may be Add burn. Keep the shown epoch
## and the meaning of that click until the pilot chooses a new time.
const IDLE := "Pick a point on the path or time ruler to draft a burn. Drag a tick to move a burn."
const EXPIRED := "This epoch has passed. Set a future time or choose + New burn for 60 s from now."
const LATE := "This epoch has passed. An armed schedule will attempt the burn when time advances."
var commands := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("epoch." + id, actual, expected)


func _hint(tag: String, expected: String) -> void:
	var label: Label = planner.ui.labels.hint
	check(tag + ".cue", [label.text, label.tooltip_text], [expected, expected])
	var px := label.get_theme_font_size("font_size")
	var ink := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	ink += label.get_theme_stylebox("normal").get_minimum_size()
	check(tag + ".fit", label.is_visible_in_tree() and px >= 14 and label.get_line_count() == 1 \
		and ink.x <= minf(819.0, label.size.x) and ink.y <= label.size.y, true)


func _empty(tag: String, epoch: float, expected: String) -> void:
	var ui = planner.ui
	var draft := {"id":"draft", "epoch_s":epoch, "forward_mps":0.0, "outward_mps":0.0, "normal_mps":0.0}
	check(tag + ".draft", ui.fields.Epoch.is_visible_in_tree() and ui.fields.Epoch.text == String.num(epoch, 12) \
		and planner.editing == draft and ui.read_edit() == draft and not planner.has_burn_edit() \
		and planner.selected_id.is_empty() and planner.proposed().is_empty(), true)
	check(tag + ".controls", ui.buttons.Apply.is_visible_in_tree() and ui.buttons.Apply.text == "Add burn" \
		and not ui.buttons.Apply.disabled and ui.buttons.NewBurn.is_visible_in_tree() \
		and ui.buttons.NewBurn.text == "+ New burn" and not ui.buttons.NewBurn.disabled \
		and ui.buttons.Arm.disabled and not ui.buttons.Discard.is_visible_in_tree(), true)
	check(tag + ".flight", planner.reading.now_s == line.clock_s and not planner.running and deck.rate == 0.0 \
		and not line.burns().active() and line.burns().snapshot().nodes.is_empty() and line.control_owner() == "manual", true)
	_hint(tag, expected)


func _step(seconds: String) -> void:
	await text_in(_path("Interval"), seconds)
	await _desk("Advance")


func _coast() -> void:
	_empty("open", 480.0, IDLE)
	var queue: Dictionary = line.burns().snapshot()
	await _step("120")
	check("coast.time", [line.clock_s, line.active().state.tick, planner.ui.labels.clock.text], [540.0, 64800, "T+540.00 s"])
	_empty("coast", 480.0, EXPIRED)
	await capture("epoch_expired")
	var held := var_to_bytes([app.session.snapshot(), line.active().state])
	# Play and pause in the same input batch to keep the flight tick fixed.
	_tap(_path("Play"))
	check("play.running", [planner.running, deck.rate], [true, 1.0])
	_hint("play", "The vessel positions are live. Pause for a new forecast.")
	_tap(_path("Play"))
	await _wait()
	_hint("pause", EXPIRED)
	await _desk("Results")
	check("results.hidden", planner.ui.fields.Epoch.is_visible_in_tree(), false)
	_hint("results", IDLE)
	await _desk("Burn")
	await text_in(_path("Horizon"), ".")
	await _wait()
	_hint("error", "Enter a nonnegative forecast duration in seconds.")
	await text_in(_path("Horizon"), "120")
	await _wait()
	_hint("repair", EXPIRED)
	await _desk("NewBurn")
	check("fresh.draft", [planner.ui.fields.Epoch.text, planner.editing.epoch_s, planner.dirty], ["600.0", 600.0, true])
	check("fresh.cue", planner.ui.labels.hint.text.contains("passed"), false)
	await capture("epoch_fresh")
	await _desk("Discard")
	check("fresh.unchanged", var_to_bytes([app.session.snapshot(), line.active().state]) == held \
		and line.burns().snapshot() == queue and commands.is_empty(), true)


func _boundary() -> void:
	await _step("60")
	check("equal.time", [line.clock_s, line.active().state.tick], [600.0, 72000])
	_empty("equal", 600.0, IDLE)
	# Half a tick later the displayed clock still rounds to T+600.00.
	await _step("0.004166666666666667")
	check("half.time", [line.clock_s, line.active().state.tick, planner.ui.labels.clock.text], \
		[72000.5 / 120.0, 72000, "T+600.00 s"])
	_empty("half", 600.0, EXPIRED)
	await _step("0.9958333333333333")
	check("past.time", line.clock_s, 601.0)


func _deliberate() -> void:
	var ui = planner.ui
	var held := var_to_bytes([app.session.snapshot(), line.active().state])
	await text_in(_path("Epoch"), "-")
	await _wait()
	check("partial.kept", ui.fields.Epoch.text == "-" and planner.has_burn_edit() and ui.read_edit().is_empty(), true)
	_hint("partial", planner.INVALID_BURN)
	await text_in(_path("Epoch"), "479.1250")
	await text_in(_path("Forward"), "30")
	await _wait()
	_hint("typed", LATE)
	var add: Button = ui.buttons.Apply
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = add.get_global_rect().get_center()
		event.pressed = down
		root.push_input(event, true)
		if down:
			await process_frame
			check("typed.held", add.is_pressed() and ui.fields.Epoch.text == "479.1250" and commands.is_empty() \
				and var_to_bytes([app.session.snapshot(), line.active().state]) == held, true)
	await _wait()
	var request := {"epoch_s":479.125, "forward_mps":30.0, "outward_mps":0.0, "normal_mps":0.0}
	check("add.request", commands, [["add", request]])
	var saved := request.duplicate()
	saved.id = "node-1"
	check("add.saved", line.burns().snapshot().nodes, [saved])
	check("add.manual", [planner.selected_id, line.burns().active(), line.control_owner()], ["node-1", false, "manual"])
	_hint("saved", LATE)
	await _desk("Arm")
	check("arm.explicit", line.burns().active() and line.control_owner() == "burn" and line.clock_s == 601.0, true)
	await _step("0.05")
	check("fire.started", planner.firing() and planner.reading.progress.started_s == 601.0, true)
	_hint("fire", "Engine firing. The forecast uses the remaining impulse. Disarm to interrupt this burn.")
	# Courier can still be firing 40 s after ignition. Keep each Advance
	# shorter than the 60 s lead so we see the fresh default before expiry.
	for i in 3:
		await _step("40")
		if not line.burns().active():
			break
	var flown: Dictionary = line.burns().snapshot()
	var receipt: Dictionary = flown.history.front() if flown.history else {}
	check("finish.receipt", flown.history.size() == 1 and receipt.outcome == "Maneuver complete" \
		and receipt.epoch_s == 479.125 and receipt.started_s == 601.0 and receipt.used_kg > 0.0, true)
	# The first refresh with an empty schedule may occur mid-Advance.
	var epoch: float = planner.editing.epoch_s
	check("finish.future", not receipt.is_empty() and epoch >= receipt.ended_s + 60.0 \
		and epoch > line.clock_s and epoch <= line.clock_s + 60.0, true)
	_empty("finish", epoch, IDLE)
	await _step("61")
	_empty("again", epoch, EXPIRED)
	check("again.unchanged", line.burns().snapshot() == flown and commands == [["add", request], ["arm", {}]], true)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://epoch-cue.json"
	root.add_child(app)
	await process_frame
	await click("Workshop/Files")
	await click("Workshop/Overlay/Courier")
	await click("Workshop/SaveDesign")
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	_tap("Range/Power/Guide")
	_tap("Range/Time/Speed0")
	await _advance("420")
	check("parking", [line.active().state.name, line.computer().status, line.clock_s], ["Courier", "Orbit established", 420.0])
	await _open()
	planner.command_requested.connect(func(action, args): commands.append([action, args.duplicate(true)]))
	await _coast()
	await _boundary()
	await _deliberate()
	print("DONE ", count)
	quit(1 if failed else 0)

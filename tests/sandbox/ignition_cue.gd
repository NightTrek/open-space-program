extends "res://tests/program.gd"
## Follow the same paused ignition across the compact and detailed flight controls.
const Sequence = preload("res://client/sandbox/flight_stages/sequence.gd")
const TOP := "FlightView/Top/"
const OUT := "FlightView/Exterior/"
const LIT := "Manual · Lit → 1× by Pause"
const HINT := "Engine lit. Select 1× beside Pause to start the clock."
const SPEECH := "Manual. " + HINT
const FULL := "Manual    Enter  →  1×"
const IDLE := "Advance by a flight interval in seconds"
const STAGES := [
	{"stage": 0, "events": [{"id": 7, "name": "Towline", "release": false}]},
	{"stage": 1, "events": [{"id": 4, "name": "Kite", "release": false},
		{"id": 5, "name": "Fallow 160", "release": true}]}]
const EVENTS := [{"body": 0, "kind": "On pad", "time": 0.0}, {"body": 0, "kind": "Stage 0", "time": 0.0}]
var deck
var line
var status: Label
var hint: Label
var queue: Dictionary
var commands := []


func _fits(label: Label, expected: Vector2, points: int) -> bool:
	var font := label.get_theme_font("font")
	var room := label.size - label.get_theme_stylebox("normal").get_minimum_size()
	var occupied := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, points)
	return label.is_visible_in_tree() and label.size == expected and label.get_line_count() == 1 \
		and label.get_theme_font_size("font_size") == points and occupied.x <= room.x and occupied.y <= room.y


func _pad(tag: String, flight: int, epoch: float, lit: bool, demand: float) -> void:
	var s: Dictionary = line.active().state
	check(tag + "vehicle", [line.current().id, line.focus, line.pieces().size(), line.primary_id(), s.name, s.phase],
		[flight, 0, 1, "vela", "Spire", "pad"])
	check(tag + "clock", [line.clock_s, line.current().epoch_s, s.tick, s.partial_tick, s.elapsed_s, deck.rate, deck.busy()],
		[epoch, epoch, 0, 0.0, 0.0, 0.0, false])
	check(tag + "owner", [line.control_owner(), line.computer().active(), line.burns().snapshot() == queue],
		["manual", false, true])
	check(tag + "power", [s.controls.throttle, s.thrust_n, s.flow_kg_s, s.fuel_kg],
		[demand, 0.0, 0.0, 25700.0])
	var motors := []
	for part in s.parts:
		if part.part_id in ["towline", "kite"]:
			motors.append([part.id, part.part_id, part.enabled, part.lit])
	check(tag + "engines", motors, [[4, "kite", true, false], [7, "towline", true, lit]])
	check(tag + "events", line.current().events, EVENTS.slice(0, 2 if lit else 1))
	check(tag + "next", [s.stage, Sequence.groups(line.active())], [int(lit), STAGES.slice(int(lit))])


func _compact(tag: String, text: String) -> void:
	check(tag + "compact", status.text, text)
	if text == LIT:
		check(tag + "speech", status.accessibility_name, SPEECH)
		check(tag + "tooltip", status.tooltip_text, SPEECH)
	else:
		check(tag + "clear", "Engine lit" in status.accessibility_name, false)
		check(tag + "tooltip", status.tooltip_text, "Manual" if text == FULL else text)
	check(tag + "status_fit", _fits(status, Vector2(210, 26), 15), true)


func _panel(tag: String, text: String) -> void:
	check(tag + "hint", hint.text, text)
	check(tag + "hint_name", hint.accessibility_name, text)
	check(tag + "hint_fit", _fits(hint, Vector2(385, 27), 13), true)


# Keep both photographs even if either presentation has lost the cue.
func _inspect(step: String, lit: bool, demand: float, photos: bool, flight := 1, epoch := 0.0) -> void:
	var tag := "ignition." + step + "."
	var before: Dictionary = app.session.snapshot().duplicate(true)
	_pad(tag, flight, epoch, lit, demand)
	var stage: Button = app.get_node(OUT + "Stage")
	check(tag + "free", [root.gui_get_focus_owner() == null, hint.is_visible_in_tree(),
		stage.is_visible_in_tree(), stage.disabled, stage.text], [true, false, true, false, "Stage 01" if lit else "Stage 00"])
	var cue := lit and demand > 0.0
	_compact(tag, LIT if cue else (FULL if not lit and demand == 1.0 else "Manual"))
	if photos:
		await capture("ignition_" + step + "_compact")
	await press(KEY_F3)
	check(tag + "panel", [root.gui_get_focus_owner() == null, status.is_visible_in_tree(),
		deck.get_node("Power")._flight.text], [true, false, "Manual"])
	_panel(tag, HINT if cue else IDLE)
	if lit:
		check(tag + "event_strip", deck.get_node("Time")._status.text, "Primary    /    T+ 0.00 s    /    Stage 0")
	if photos:
		await capture("ignition_" + step + "_panel")
	await press(KEY_F3)
	check(tag + "unchanged", [app.session.snapshot() == before, deck.rate, deck.busy(), root.gui_get_focus_owner() == null],
		[true, 0.0, false, true])


func _play() -> void:
	var play: Button = app.get_node(TOP + "Play")
	var pause: Button = app.get_node(TOP + "Pause")
	check("ignition.play", [play.text, play.is_visible_in_tree(), pause.button_pressed,
		pause.get_global_rect().end.x <= play.global_position.x], ["1×", true, true, true])
	await click(TOP + "Play")
	check("ignition.manual", [deck.rate, line.control_owner(), play.button_pressed], [1.0, "manual", true])
	# Allow half a second of real 1× flight, long enough for Towline to spool up.
	for i in ceili(0.5 * Engine.physics_ticks_per_second):
		await physics_frame
	await process_frame
	var s: Dictionary = line.active().state
	check("ignition.flight", [s.tick > 0, s.thrust_n > 0.0, s.fuel_kg < 25700.0, s.vertical_mps > 0.0,
		s.phase, s.stage, line.current().events.map(func(e): return e.kind)],
		[true, true, true, true, "ascent", 1, ["On pad", "Stage 0", "Liftoff"]])
	_compact("ignition.running.", "Manual")
	await press(KEY_F3)
	_panel("ignition.running.", IDLE)
	await click("Range/Time/Speed0")
	await press(KEY_F3)
	check("ignition.paused", [deck.rate, line.clock_s > 0.0, line.control_owner(),
		line.burns().snapshot() == queue], [0.0, true, "manual", true])


# Use two real clicks in one input batch so Guide cannot advance a tick before Pause.
func _tap(path: String) -> void:
	var button: Button = app.get_node(path)
	var available := button.is_visible_in_tree() and not button.disabled
	check("ignition.tap." + String(button.name), available, true)
	if not available:
		return
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		event.position = button.get_global_rect().get_center()
		root.push_input(event, true)


func _second_flight() -> void:
	var epoch: float = line.clock_s
	var first: Dictionary = line.current().snapshot().duplicate(true)
	await click("Nav/Workshop")
	await click("AssemblyFloor/Toolbar/Fly")
	await press(KEY_F3)
	await press(KEY_Z)
	await press(KEY_ENTER)
	await press(KEY_F3)
	await _inspect("second", true, 1.0, false, 2, epoch)
	check("ignition.first_preserved", line.flights[0].snapshot() == first, true)
	_tap(OUT + "Guide")
	check("ignition.accepted", [deck.rate, line.control_owner()], [1.0, "ascent"])
	_tap(TOP + "Pause")
	await process_frame
	await process_frame
	check("ignition.guided", [deck.rate, line.clock_s, line.active().state.tick, line.active().state.stage,
		line.control_owner(), line.current().events.back().kind], [0.0, epoch, 0, 1, "ascent", "Vertical departure"])
	_compact("ignition.guided.", "Vertical departure")
	await press(KEY_F3)
	_panel("ignition.guided.", IDLE)


# Select power before staging. Enter must leave the slider without staging.
func _partial_flight() -> void:
	var epoch: float = line.clock_s
	var guided: Dictionary = line.current().snapshot().duplicate(true)
	var start := commands.size()
	await press(KEY_F3)
	await click("Nav/Workshop")
	await click("AssemblyFloor/Toolbar/Fly")
	await process_frame
	check("ignition.third", [app.page, line.current().id, line.active().state.controls.throttle], ["Range", 3, 0.0])
	await press(KEY_F3)
	var slider: HSlider = deck.get_node("Power/Throttle")
	for down in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.position = slider.get_global_rect().get_center()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		mouse.pressed = down
		root.push_input(mouse, true)
	await process_frame
	check("ignition.midpoint", [slider.has_focus(), slider.value], [true, 0.497])
	if not slider.has_focus():
		return
	await press(KEY_ENTER)
	await press(KEY_F3)
	await _inspect("unlit", false, 0.497, false, 3, epoch)
	await press(KEY_ENTER)
	await _inspect("partial", true, 0.497, true, 3, epoch)
	await press(KEY_X)
	await _inspect("partial_cut", true, 0.0, false, 3, epoch)
	# A single step above Cut still rounds to 0% on the dial.
	await press(KEY_F3)
	for i in 60:
		if slider.has_focus():
			break
		await press(KEY_TAB)
	check("ignition.step", [slider.has_focus(), slider.value, slider.step], [true, 0.0, 0.001])
	if not slider.has_focus():
		return
	await press(KEY_RIGHT)
	await press(KEY_ENTER)
	await press(KEY_F3)
	await _inspect("minimum", true, 0.001, true, 3, epoch)
	check("ignition.slider_commands", commands.slice(start),
		[["throttle", 0.497], ["stage", 0.0], ["cut", 0.0], ["throttle", 0.001]])
	check("ignition.guide_preserved", line.flights[1].snapshot() == guided, true)


func run() -> void:
	var scene: String = ProjectSettings.get_setting("application/run/main_scene")
	check("ignition.boot", change_scene_to_file(scene), OK)
	if failed:
		quit(1)
		return
	await scene_changed
	await process_frame
	app = current_scene
	DirAccess.make_dir_recursive_absolute("res://reports")
	await click("AssemblyFloor/Toolbar/Fly")
	line = app.session.line
	check("ignition.rollout", [app.page, line.flights.size()], ["Range", 1])
	if failed:
		quit(1)
		return
	deck = app.panels.Range
	status = app.get_node(OUT + "Status")
	hint = deck.get_node("Time/Hint")
	queue = line.burns().snapshot().duplicate(true)
	check("ignition.empty", [queue.nodes, queue.run], [[], {}])
	deck.get_node("Power").request.connect(func(key, value): commands.append([key, value]))
	await press(KEY_Z)
	await _inspect("full", false, 1.0, true)
	await press(KEY_ENTER)
	await _inspect("lit", true, 1.0, true)
	await press(KEY_X)
	await _inspect("cut", true, 0.0, true)
	await press(KEY_Z)
	await _inspect("restored", true, 1.0, false)
	await _play()
	await _second_flight()
	check("ignition.commands", commands, [["throttle", 1.0], ["stage", 0.0], ["cut", 0.0],
		["throttle", 1.0], ["throttle", 1.0], ["stage", 0.0]])
	await _partial_flight()
	print("DONE ", count)
	quit(1 if failed else 0)

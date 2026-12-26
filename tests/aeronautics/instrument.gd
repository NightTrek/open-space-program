extends SceneTree
## The actual rigid vehicle, display, input stack and parent-facing signals.
const DISPLAY := "res://client/aeronautics/view.gd"
const Craft = preload("res://core/rigid/craft.gd")
const Library = preload("res://core/drafting/library.gd")
const Pilot = preload("res://core/aeronautics/pilot.gd")
const F = Craft.F
const R := Craft.O.Flight.RADIUS
var page
var aircraft := Craft.new()
var pilot := Pilot.new()
var count := 0
var failed := 0
var playing := false
var actions := []
var closes := 0


class Keyboard extends Control:
	var instrument

	func _input(event: InputEvent) -> void:
		if event is InputEventKey and instrument:
			instrument.keyboard(event)


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed += int(not ok)
	count += 1
	print("CASE ", JSON.stringify({"id": "RUNWAY_UI." + id, "ok": ok, "actual": actual, "expected": expected}))


func _initialize() -> void:
	call_deferred("_exercise")


func _sync(message := "") -> void:
	page.present(aircraft, pilot, playing, message)


func _command(action: String, args: Dictionary) -> void:
	actions.append([action, args.duplicate(true)])
	var ok := true
	match action:
		"engage":
			ok = pilot.engage(aircraft, args.mode, args.options)
		"cancel": pilot.cancel(aircraft)
		"stage":
			pilot.cancel(aircraft)
			aircraft.stage()
		_: ok = false
	_sync("" if ok else pilot.reason)


func _play(on: bool) -> void:
	playing = on
	_sync()


func _advance(seconds: float) -> void:
	var ok := pilot.advance(aircraft, seconds)
	_sync("" if ok else pilot.reason)


func _exercise() -> void:
	var available := ResourceLoader.exists(DISPLAY)
	check("entry", available, true)
	if available:
		var library := Library.new()
		check("design", library.example("swift"), true)
		check("body", aircraft.configure(library.bench.resolved(), {"hz": 60}), true)
		var parent := Keyboard.new()
		root.add_child(parent)
		page = load(DISPLAY).new()
		page.position = Vector2(0, 76)
		page.size = Vector2(1280, 724)
		parent.instrument = page
		page.command_requested.connect(_command)
		page.play_requested.connect(_play)
		page.advance.connect(_advance)
		page.back.connect(func(): closes += 1)
		_sync()
		parent.add_child(page)
		await process_frame
		await departure()
		await arrival(library.bench.resolved())
	print("DONE ", count)
	quit(1 if failed else 0)


func control(id: String) -> Control:
	return page.find_child(id, true, false)


func click(id: String) -> void:
	var position := control(id).get_global_rect().get_center()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = position
		root.push_input(event, true)


func key(code: Key, unicode := 0) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		event.unicode = unicode
		root.push_input(event, true)


func enter(id: String, value: String) -> void:
	var edit: LineEdit = control(id)
	edit.grab_focus()
	edit.select_all()
	for character in value:
		key(character.to_upper().unicode_at(0), character.unicode_at(0))
	key(KEY_ESCAPE)


func capture(tag: String) -> void:
	await process_frame
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image().get_region(Rect2i(page.get_global_rect()))
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("png." + tag, frame.save_png("res://reports/runway_ui_" + tag + ".png"), OK)
	var colors := {}
	var blue := 0
	var amber := 0
	var white := 0
	for x in range(365, 824, 2):
		for y in range(132, 455, 2):
			var color := frame.get_pixel(x, y)
			colors[color.to_rgba32()] = true
			blue += int(color.b > 0.41 and color.b - color.r > 0.14)
			amber += int(color.r - color.b > 0.12)
			white += int(color.r > 0.8 and color.g > 0.8 and color.b > 0.8)
	check("contrast." + tag, white > 40 and colors.size() > 200, true)
	if tag != "pattern":
		check("horizon." + tag, blue > 900 and amber > 700, true)


func departure() -> void:
	var start := aircraft.snapshot()
	check("idle", pilot.active(), false)
	check("initial.choice", page.selected, "circuit")
	check("initial.engine", page.reading.lit, false)
	check("initial.advice", control("Hint").text.contains("Stage"), true)
	check("initial.preview", control("Draft").text, "PREVIEW")
	check("initial.return", control("Return").is_visible_in_tree(), true)
	var sight = control("Director")
	check("sight.centre", sight.project([0.0, 1.0, 0.0]), Vector2(282, 176))
	check("sight.up", sight.project([0.0, 4.0, 1.0]), Vector2(282, 75))
	check("sight.right", sight.project([1.0, 4.0, 0.0]), Vector2(383, 176))
	check("sight.behind", sight.project([0.0, -1.0, 0.0]).is_finite(), false)
	check("sight.ground", sight.cues.is_empty(), true)
	await capture("lineup")
	click("Approach")
	check("choice.approach", page.selected, "approach")
	click("Cruise")
	check("choice.cruise", page.selected, "cruise")
	enter("Heading", "65")
	enter("Bank", "-28")
	click("Pattern")
	check("pattern.open", control("Route").visible, true)
	click("Horizon")
	check("horizon.open", control("Director").visible, true)
	check("preview.unchanged", aircraft.snapshot() == start and actions.is_empty(), true)
	enter("Airspeed", "bad")
	click("Engage")
	check("invalid.unchanged", actions.is_empty(), true)
	enter("Airspeed", "65")
	click("Stage")
	check("ignite.action", actions.back()[0], "stage")
	check("ignite.body", page.reading.lit, true)
	check("ignite.trim", page.reading.trim.converged, true)
	check("ignite.keeps_choice", page.selected, "cruise")
	check("ignite.keeps_heading", control("Heading").text, "65")
	enter("Airspeed", "30")
	await process_frame
	check("unsafe.preview", page.reading.trim.converged, false)
	check("unsafe.warning", control("Hint").text.contains("trim"), true)
	click("Engage")
	check("unsafe.allowed", pilot.mode, "cruise")
	check("unsafe.still", aircraft.state.tick, 0)
	enter("Airspeed", "65")
	enter("Altitude", "120")
	click("Engage")
	check("engage.cruise", pilot.mode, "cruise")
	check("engage.height", pilot.snapshot().options.altitude_m, 120.0)
	check("engage.direction", pilot.snapshot().options.heading_deg, 65.0)
	check("engage.bank", pilot.snapshot().options.bank_deg, -28.0)
	check("engage.actions", actions.size(), 3)
	check("engage.status", control("Draft").text, "ACTIVE")
	click("Play")
	check("time.play", playing, true)
	key(KEY_SPACE)
	check("time.pause", playing, false)
	enter("Interval", "-6")
	click("Advance")
	check("time.invalid", aircraft.state.tick, 0)
	enter("Interval", "12.375")
	click("Advance")
	check("time.progress", aircraft.state.elapsed_s, 12.375)
	check("live.climb", page.reading.climb_mps > 0.0, true)
	check("live.wheels", page.reading.controls.gear, 0.0)
	check("live.turn", page.reading.bank_deg < -12.0, true)
	check("live.speed", page.reading.airspeed_mps > 45.0, true)
	check("live.actuator", page.reading.authority.positive_nm[0] > 0.0, true)
	check("live.owner", page.reading == pilot.view(aircraft), true)
	check("live.velocity", sight.cues.has("path"), true)
	check("live.guide", control("Guide").text.contains("Bank"), true)
	await capture("turn")
	var armed := pilot.snapshot()
	click("Circuit")
	click("Pattern")
	check("preview.active", pilot.snapshot() == armed, true)
	check("preview.pending", control("Draft").text, "PREVIEW")
	check("preview.plan_inside", Rect2(31, 51, 502, 148).has_point(control("Route").point), true)
	await capture("pattern")
	var saved := aircraft.snapshot()
	click("Cancel")
	check("manual.clear", pilot.active(), false)
	check("manual.motion", aircraft.state.velocity_mps, saved.velocity_mps)
	check("manual.throttle", aircraft.state.controls.throttle, saved.controls.throttle)
	check("manual.pitch", aircraft.state.controls.pitch, 0.0)


func arrival(swift: Dictionary) -> void:
	aircraft = Craft.new()
	pilot = Pilot.new()
	var setup := {"position_m": [0.0, R + 50.0, 690.0], "velocity_mps": [0.0, -2.7, -48.9],
		"hz": 60, "environment": {"wind_mps": [3.0, 0.0, -1.0]}}
	check("arrival.make", aircraft.configure(swift, setup), true)
	_sync()
	click("Horizon")
	click("Stage")
	click("Approach")
	enter("ApproachSpeed", "48")
	enter("Slope", "3.2")
	click("Engage")
	check("arrival.mode", pilot.mode, "approach")
	enter("Interval", "11")
	click("Advance")
	check("arrival.crab", page.reading.nose_deg < -3.0, true)
	check("arrival.ground", absf(page.reading.track_deg) < 0.2, true)
	check("arrival.visible", control("Director").cues.has("aim"), true)
	check("arrival.track_cue", control("Director").cues.has("path"), true)
	check("arrival.distance", control("Guide").text.contains("Clearance"), true)
	var cues: Dictionary = control("Director").cues
	check("arrival.right_of_nose", cues.path.x > 300 and cues.aim.x > 300, true)
	check("arrival.aligned", cues.path.distance_to(cues.aim) < 4.0, true)
	await capture("final")
	enter("Interval", "22")
	click("Advance")
	check("landed", pilot.status, "Parked")
	check("strip", page.reading.over, true)
	check("braked", page.reading.ground_mps < 0.2, true)
	check("land.timeline", aircraft.state.elapsed_s, 33.0)
	check("land.manual", control("Cancel").disabled, true)
	check("land.cue", control("Guide").text.contains("remaining"), true)
	page.present(aircraft, null, false, "")
	check("inspect.only", control("Stage").disabled and control("Engage").disabled, true)
	check("inspect.note", control("Hint").text.contains("separated"), true)
	_sync("Range changed")
	check("host.failure", control("Hint").text, "Range changed")
	control("Interval").grab_focus()
	key(KEY_R)
	check("key.editing", closes, 0)
	key(KEY_ESCAPE)
	key(KEY_R)
	check("key.return", closes, 1)
	key(KEY_ESCAPE)
	check("key.escape", closes, 2)
	click("Return")
	check("key.click", closes, 3)

extends "res://tests/program.gd"
## Press the actual header and the uncovered exterior in the shipped sandbox.
const SPANS := {
	"Camera":[467,114], "Fit":[587,46], "Flights":[639,92], "Measure":[737,85],
	"Map":[828,74], "Burns":[908,90], "Landing":[1004,108]
}
const FREE := Vector2(640, 340)
const OUTSIDE := Vector2(4, 640)
var deck
var sky
var ship := ""
var received := ""
var actions := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	count += 1
	failed = failed or not ok
	print("CASE ", JSON.stringify({"id":"HEADER_INPUT." + ship + "." + id,
		"actual":actual, "expected":expected, "ok":ok}))


func _move(point: Vector2, delta := Vector2.ZERO, mask := 0) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	event.relative = delta
	event.button_mask = mask
	root.push_input(event, true)


func _mouse(point: Vector2, key: MouseButton, down: bool, twice := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = key
	event.pressed = down
	event.double_click = twice
	root.push_input(event, true)


func _click(point: Vector2, key := MOUSE_BUTTON_LEFT, twice := false) -> void:
	_mouse(point, key, true, twice)
	_mouse(point, key, false)


func _down(id: String) -> void:
	received = id


func _fired(id: String) -> void:
	actions.append(id)


# Cancel by releasing off the button. This measures all the pixels without
# opening a new instrument for every one. Exercise real actions below.
func _owner(point: Vector2, key := MOUSE_BUTTON_LEFT, twice := false) -> String:
	received = ""
	_mouse(point, key, true, twice)
	var owner: String = "Sky" if sky._drag else received
	if received:
		_move(OUTSIDE, OUTSIDE - point, MOUSE_BUTTON_MASK_LEFT)
	_mouse(OUTSIDE, key, false)
	return "Held" if sky._drag else owner


func _span(button: Button, y: int) -> void:
	var rect := button.get_global_rect()
	var hover := 0
	var left := 0
	var right := 0
	var wheel := 0
	var twice := 0
	for x in range(int(rect.position.x), int(rect.end.x)):
		var point := Vector2(x, y)
		_move(point)
		hover += int(root.gui_get_hovered_control() == button)
		left += int(_owner(point) == button.name)
		right += int(_owner(point, MOUSE_BUTTON_RIGHT) == "")
		var before: float = sky._zoom
		_click(point, MOUSE_BUTTON_WHEEL_DOWN)
		var down: float = sky._zoom
		_click(point, MOUSE_BUTTON_WHEEL_UP)
		wheel += int(down == before and sky._zoom == before)
		if sky._zoom == 1.0:
			_click(FREE, MOUSE_BUTTON_WHEEL_UP)
		before = sky._zoom
		var owner := _owner(point, MOUSE_BUTTON_LEFT, true)
		twice += int(owner == button.name and sky._zoom == before and before != 1.0)
	var width := int(rect.size.x)
	check("%s.row%d" % [button.name, y], [hover, left, right, wheel, twice],
		[width, width, width, width, width])


func _ownership() -> void:
	var matches := true
	for id in SPANS:
		var button: Button = deck.get_node(id)
		var rect := Rect2(SPANS[id][0], 86, SPANS[id][1], 32)
		matches = matches and button.get_global_rect() == rect and button.is_visible_in_tree() and not button.disabled
		button.button_down.connect(_down.bind(id))
		button.pressed.connect(_fired.bind(id))
	check("buttons", matches, true)
	for y in [116,117]:
		for id in SPANS:
			_span(deck.get_node(id), y)
		var open := 0
		for x in range(260,1020):
			var point := Vector2(x, y)
			if not SPANS.keys().any(func(id): return deck.get_node(id).get_global_rect().has_point(point)):
				open += int(_owner(point) == "Sky")
		check("gaps%d" % y, open, 243)
	var clear := 0
	for x in range(260,1020):
		clear += int(_owner(Vector2(x,118)) == "Sky")
	check("first_clear", clear, 760)
	check("no_activation", actions, [])


func _gestures() -> void:
	_click(FREE, MOUSE_BUTTON_LEFT, true)
	var start: Transform3D = sky.camera.transform
	var corners := [Vector2(260,118), Vector2(1019,118), Vector2(260,650), Vector2(1019,650)]
	var beyond := [Vector2(259,118), Vector2(1020,118), Vector2(260,651), Vector2(1019,651)]
	check("bounds", corners.all(func(p): return _owner(p) == "Sky") and beyond.all(func(p): return _owner(p) == ""), true)
	_click(Vector2(260,650), MOUSE_BUTTON_WHEEL_DOWN)
	var enlarged: float = sky._zoom
	_click(Vector2(260,651), MOUSE_BUTTON_WHEEL_UP)
	check("bottom", enlarged > 1.0 and sky._zoom == enlarged, true)
	for key in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		var point := Vector2(744,118)
		var edge := Vector2(770,116)
		_click(point, MOUSE_BUTTON_WHEEL_UP)
		var zoom: float = sky._zoom
		var before: Transform3D = sky.camera.transform
		_mouse(point, key, true)
		_move(edge, edge - point, MOUSE_BUTTON_MASK_LEFT if key == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT)
		check("cross%d" % key, sky._drag and sky._angle != Vector2.ZERO and sky.camera.transform != before and zoom < enlarged, true)
		_mouse(OUTSIDE if key == MOUSE_BUTTON_LEFT else edge, key, false)
		var stopped: Transform3D = sky.camera.transform
		_move(FREE, FREE - edge)
		check("release%d" % key, not sky._drag and sky.camera.transform == stopped and actions.is_empty(), true)
		_click(point, key, true)
		check("reset%d" % key, sky.camera.transform == start and sky._zoom == 1.0 and sky._angle == Vector2.ZERO, true)


func _activate(id: String, point: Vector2) -> bool:
	var next: String = sky.CAMERAS[(sky._mode + 1) % sky.CAMERAS.size()]
	if id == "Fit":
		_click(FREE, MOUSE_BUTTON_WHEEL_DOWN)
	actions.clear()
	# Direct presses have no preceding motion. Hover may still refer to a
	# different control when the camera receives the event.
	_click(point)
	var ok: bool = actions == [id] and not sky._drag
	match id:
		"Camera": ok = ok and sky.camera_name() == next and deck.get_node(id).text == next
		"Fit": ok = ok and sky._zoom == 1.0
		"Flights", "Measure":
			ok = ok and deck._report.visible and deck._report._tabs == ("flights" if id == "Flights" else "sensors")
		"Map": ok = ok and deck.chart.visible and not sky.visible
		"Burns", "Landing":
			var page := "Planner" if id == "Burns" else "Descent"
			ok = ok and deck.pages.current != null and deck.pages.current.name == page and not sky.visible
	if deck.chart.visible:
		await press(KEY_M)
	elif deck._report.visible or deck.pages.current:
		await press(KEY_ESCAPE)
	return ok and sky.is_visible_in_tree() and not deck._report.visible and not deck.pages.current


func _commands() -> void:
	for id in SPANS:
		var area: Rect2 = deck.get_node(id).get_global_rect()
		check(id + ".centre", await _activate(id, area.get_center()), true)
		check(id + ".first", await _activate(id, Vector2(area.position.x,116)), true)
		check(id + ".last", await _activate(id, Vector2(minf(area.end.x - 1, 1019),117)), true)
	var next: String = sky.CAMERAS[(sky._mode + 1) % sky.CAMERAS.size()]
	await press(KEY_C)
	check("camera_key", sky.camera_name(), next)
	await press(KEY_M)
	var opened: bool = deck.chart.visible and not sky.visible
	await press(KEY_M)
	check("map_key", opened and sky.visible and not deck.chart.visible, true)


func _flight(name: String) -> void:
	ship = name
	actions.clear()
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://header-input-" + name + ".json"
	root.add_child(app)
	await process_frame
	if name == "Swift":
		await click("Workshop/Horizontal")
	await click("Workshop/Fly")
	deck = app.panels.Range
	sky = deck.sky
	var line = app.session.line
	check("craft", [line.active().state.name, line.clock_s, line.active().state.stage], [name, 0.0, 0])
	check("exterior", sky.get_global_rect(), Rect2(0,76,1280,724))
	_move(OUTSIDE)
	await process_frame
	await capture("header_" + name.to_lower())
	await click("Nav/Save")
	var path: String = app.slot + ".workshop"
	var saved := FileAccess.get_file_as_bytes(path)
	check("saved", not saved.is_empty(), true)
	var initial: Dictionary = app.session.snapshot().duplicate(true)
	_ownership()
	_gestures()
	await _commands()
	check("unchanged", app.session.snapshot() == initial, true)
	check("paused", [line.clock_s, line.active().state.stage, deck.rate, deck.busy()], [0.0, 0, 0.0, false])
	check("checkpoint", FileAccess.get_file_as_bytes(path) == saved, true)
	app.queue_free()
	await process_frame


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	await _flight("Spire")
	await _flight("Swift")
	print("DONE ", count)
	quit(1 if failed else 0)

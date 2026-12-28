extends "res://tests/program.gd"
## Follow a steering hold through the standalone Departure page. The H page,
## the flight deck and an embedded popup can see different parts of one press.
const PATH := "Range/Departure/"
const REASON := "Enter a positive orbital altitude around a gravitating body."
var deck
var page
var line
var ship
var burns: Dictionary


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("departure_repeat." + id, actual, expected)


func _key(code: Key, down: bool, echo := false, letter := 0) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	event.echo = echo
	if down:
		event.unicode = letter if letter else (code + 32 if code == KEY_W or code == KEY_S else 0)
	root.push_input(event, true)


func _intact() -> bool:
	var s: Dictionary = ship.state
	return app == current_scene and app.page == "Range" and app.session.line == line \
		and deck.pages.current == page and page.is_visible_in_tree() and not root.gui_get_focus_owner() is LineEdit \
		and line.active() == ship and line.flights.size() == 1 and line.pieces().size() == 1 \
		and s.name == "Spire" and s.phase == "pad" and s.tick == 0 and s.partial_tick == 0.0 and s.stage == 0 \
		and s.controls.roll == 0.0 and s.controls.yaw == 0.0 \
		and s.fuel_kg == 25700.0 and s.thrust_n == 0.0 and line.burns().snapshot() == burns \
		and line.clock_s == 0.0 and deck.rate == 0.0 and not deck.busy()


func _start(tag: String) -> bool:
	check(tag + ".scene", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	app = current_scene
	await process_frame
	await click("AssemblyFloor/Toolbar/Fly")
	await process_frame
	deck = app.panels.Range
	line = app.session.line
	ship = line.active()
	burns = line.burns().snapshot()
	check(tag + ".compact", app.get_node("FlightView/Exterior/Departure").is_visible_in_tree()
		and deck.pages.current == null and line.control_owner() == "manual", true)
	var pad: Dictionary = app.session.snapshot()
	await press(KEY_H)
	page = deck.pages.current
	var shown: bool = page != null and page.name == "Departure" and page.is_visible_in_tree()
	check(tag + ".page", shown, true)
	if not shown:
		return false
	check(tag + ".pad", [_intact(), page.get_node("Height").text, page.get_node("Bearing").text,
		page.get_node("Guide").disabled, app.session.snapshot() == pad], [true, "150", "90", false, true])
	return true


func _manual(tag: String, pitch: float, keys: Array) -> void:
	check(tag, [_intact(), line.control_owner(), line.computer().active(),
		ship.state.controls.pitch, page.steering_keys(ship)], [true, "manual", false, pitch, keys])


func _height(value: String) -> void:
	await type_digits(PATH + "Height", "")
	await press(KEY_END)
	for _i in page.get_node("Height").text.length():
		await press(KEY_BACKSPACE)
	for ch in value:
		for down in [true, false]:
			_key(ch.to_upper().unicode_at(0), down, false, ch.unicode_at(0))
	await press(KEY_ESCAPE)


func _guided(tag: String, armed: Dictionary) -> void:
	check(tag, [_intact(), line.control_owner(), line.computer().state.get("target_m"),
		ship.state.controls.pitch, page.steering_keys(ship), app.session.snapshot() == armed,
		line.current().events.back().kind], [true, "ascent", 150000.0, 1.0, [], true, "Vertical departure"])


func _accept(tag: String, extra_down: bool) -> Dictionary:
	_key(KEY_W, true)
	_manual(tag + ".down", 1.0, [KEY_W])
	var held: Dictionary = ship.snapshot()
	await click(PATH + "Guide")
	var armed: Dictionary = app.session.snapshot()
	_guided(tag + ".guide", armed)
	check(tag + ".accepted", [ship.snapshot() == held, page.get_node("Guide").disabled,
		page.get_node("Status").text], [true, true, "Vertical departure"])
	var frame := Engine.get_process_frames()
	await process_frame
	await process_frame
	check(tag + ".later", Engine.get_process_frames() > frame, true)
	frame = Engine.get_process_frames()
	_key(KEY_W, true, true)
	_guided(tag + ".echo", armed)
	if extra_down:
		_key(KEY_W, true)
	_guided(tag + ".held", armed)
	_key(KEY_W, false)
	_guided(tag + ".up", armed)
	var prior: int = line.current().events.size()
	_key(KEY_W, true)
	_manual(tag + ".fresh", 1.0, [KEY_W])
	check(tag + ".event", [line.current().events.size() - prior, line.current().events.back().kind],
		[1, "Manual control"])
	var fresh: Dictionary = app.session.snapshot()
	_key(KEY_W, false)
	_manual(tag + ".neutral", 0.0, [])
	check(tag + ".frame", Engine.get_process_frames() == frame, true)
	return {"armed": armed, "fresh": fresh, "neutral": app.session.snapshot()}


func _retry(tag: String) -> Dictionary:
	await _height("1e-15")
	check(tag + ".field", [page.get_node("Height").text, _intact()], ["1e-15", true])
	_key(KEY_W, true)
	_manual(tag + ".down", 1.0, [KEY_W])
	_key(KEY_S, true)
	_manual(tag + ".opposed", 0.0, [KEY_W, KEY_S])
	var held: Dictionary = app.session.snapshot()
	var body: Dictionary = ship.snapshot()
	await click(PATH + "Guide")
	var notice: Label = page.get_node("Notice")
	check(tag + ".refused", [notice.text, line.reason, _intact(), page.steering_keys(ship),
		app.session.snapshot() == held], [REASON, REASON, true, [KEY_W, KEY_S], true])
	# A still-owned repeat clears the refusal through the ordinary manual path.
	_key(KEY_W, true)
	check(tag + ".retained", [notice.text != REASON, line.reason, page.steering_keys(ship),
		app.session.snapshot() == held], [true, "", [KEY_W, KEY_S], true])
	await _height("150")
	check(tag + ".repair", [page.get_node("Height").text, page.steering_keys(ship),
		app.session.snapshot() == held, _intact()], ["150", [KEY_W, KEY_S], true, true])
	var prior: int = line.current().events.size()
	await click(PATH + "Guide")
	var active: bool = line.control_owner() == "ascent" and line.computer().active()
	check(tag + ".accepted", [_intact(), active, line.computer().state.get("target_m"),
		ship.snapshot() == body, page.steering_keys(ship), page.get_node("Guide").disabled,
		line.current().events.size() - prior, line.current().events.back().kind],
		[true, true, 150000.0, true, [], true, 1, "Vertical departure"])
	return app.session.snapshot() if active else {}


func _schedule(tag: String, release_w: bool, armed: Dictionary) -> bool:
	await press(KEY_N)
	var planner = deck.pages.current
	var ready: bool = planner != null and planner.name == "Planner" and planner.is_visible_in_tree() \
		and not page.is_visible_in_tree() and app.session.snapshot() == armed
	check(tag + ".planner", ready, true)
	if not ready:
		return false
	var choice: OptionButton = planner.ui.nodes
	var menu := choice.get_popup()
	var edges := []
	var observe := func(event: InputEvent):
		if event is InputEventKey and event.keycode in [KEY_W, KEY_S]:
			edges.append([event.keycode, event.pressed])
	menu.window_input.connect(observe)
	await click(str(app.get_path_to(choice)))
	var opened := menu.visible and menu.item_count > 0
	check(tag + ".popup", opened, true)
	if opened and release_w:
		_key(KEY_W, false)
	await process_frame
	menu.window_input.disconnect(observe)
	var expected := [[KEY_W, false]] if release_w else []
	check(tag + ".delivery", [menu.visible, edges, app.session.snapshot() == armed], [true, expected, true])
	if not opened or not menu.visible or edges != expected:
		return false
	await press(KEY_ESCAPE)
	check(tag + ".dismiss", [menu.visible, deck.pages.current == planner], [false, true])
	await press(KEY_ESCAPE)
	var bare: bool = deck.pages.current == null and deck.sky.is_visible_in_tree() \
		and not root.gui_get_focus_owner() is LineEdit and app.page == "Range"
	check(tag + ".deck", [bare, app.session.snapshot() == armed, deck.rate, deck.busy()],
		[true, true, 0.0, false])
	return bare


func _mixed(tag: String, release_w: bool) -> Dictionary:
	if not await _start(tag):
		return {}
	var armed := await _retry(tag)
	if not armed or not await _schedule(tag, release_w, armed):
		return {}
	# In the no-release row only, retest W on another surface before its real up.
	if not release_w:
		for down in [true, false]:
			_key(KEY_W, down)
			check(tag + (".repeat" if down else ".up"), [line.control_owner(), ship.state.controls.pitch,
				deck.held_axes(app.session), app.session.snapshot() == armed], ["ascent", 0.0, [], true])
	await press(KEY_H)
	check(tag + ".reopen", [_intact(), page.steering_keys(ship), app.session.snapshot() == armed],
		[true, [], true])
	if deck.pages.current != page:
		return {}
	var prior: int = line.current().events.size()
	var frame := Engine.get_process_frames()
	_key(KEY_W, true)
	_manual(tag + ".fresh_w", 1.0, [KEY_W])
	check(tag + ".takeover", [line.current().events.size() - prior, line.current().events.back().kind],
		[1, "Manual control"])
	var fresh: Dictionary = app.session.snapshot()
	var taken: int = line.current().events.size()
	# S was never released. Its duplicate and first up must leave the new W alone.
	for down in [true, false]:
		_key(KEY_S, down)
		check(tag + (".old_s" if down else ".up_s"), [_intact(), page.steering_keys(ship),
			ship.state.controls.pitch, app.session.snapshot() == fresh], [true, [KEY_W], 1.0, true])
	_key(KEY_S, true)
	_manual(tag + ".fresh_s", 0.0, [KEY_W, KEY_S])
	_key(KEY_S, false)
	_manual(tag + ".still_w", 1.0, [KEY_W])
	_key(KEY_W, false)
	_manual(tag + ".neutral", 0.0, [])
	check(tag + ".batch", [frame == Engine.get_process_frames(), line.current().events.size() == taken,
		deck.held_axes(app.session), line.burns().snapshot() == burns], [true, true, [], true])
	return {"armed": armed, "fresh": fresh, "neutral": app.session.snapshot()}


func _compare(tag: String, control: Dictionary, other: Dictionary) -> void:
	for point in ["armed", "fresh", "neutral"]:
		check(tag + "." + point, control.has(point) and control[point] == other.get(point), true)


func run() -> void:
	var control := {}
	var repeated := {}
	if await _start("control"):
		control = await _accept("control", false)
	if await _start("duplicate"):
		repeated = await _accept("duplicate", true)
	_compare("same_page", control, repeated)

	var held := await _mixed("held", false)
	var released := await _mixed("released", true)
	_compare("round_trip", held, released)
	print("DONE ", count)
	quit(1 if failed else 0)

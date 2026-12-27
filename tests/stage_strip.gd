extends "res://tests/program.gd"
## The host owns the selection transaction. The strip only reports the installed part ID.
const PATH := "res://client/sandbox/stage_strip/strip.gd"
const Library = preload("res://core/drafting/library.gd")
const Catalog = preload("res://core/parts/catalog.gd")
const LAST := 9223372036854775807
var strip
var bay
var bench
var picks := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id":"STAGE_STRIP." + id, "ok":ok, "actual":actual, "expected":expected}))


func _move(point: Vector2) -> Control:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	root.push_input(event, true)
	return root.gui_get_hovered_control()


func _click(point: Vector2, key := MOUSE_BUTTON_LEFT) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = key
		event.position = point
		event.global_position = point
		event.pressed = down
		root.push_input(event, true)
	await process_frame


func _key(key: Key, shift := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.shift_pressed = shift
		event.pressed = down
		root.push_input(event, true)


func _tiles() -> Array:
	return strip.find_children("Part*", "Button", true, false)


func _ids() -> Array:
	return _tiles().map(func(b): return int(String(b.name).trim_prefix("Part")))


func _numbers() -> Array:
	return strip.find_children("Stage*", "Label", true, false).map(func(label): return label.text.replace("\n",""))


func _first_stages() -> Array:
	var numbers := []
	for cue in strip.find_children("First", "Label", true, false):
		var heading: Label = cue.get_parent()
		if cue.text != "First" or cue.mouse_filter != Control.MOUSE_FILTER_IGNORE or cue.focus_mode != Control.FOCUS_NONE:
			return ["unexpected cue"]
		if not cue.is_visible_in_tree() or not heading.get_global_rect().encloses(cue.get_global_rect()):
			return ["outside header"]
		if not heading.accessibility_name.contains("First") or cue.size.x < cue.get_combined_minimum_size().x:
			return ["missing or clipped text"]
		numbers.append(heading.text.replace("\n", ""))
	return numbers


func _order_hint(id: int, order: String) -> bool:
	var detail: Label = strip.get_node("Detail")
	return detail.is_visible_in_tree() and detail.text.ends_with(order) and _tile(id).accessibility_name.contains(order)


func _tile(id: int) -> Button:
	return strip.find_child("Part%d" % id, true, false)


func _marked() -> Array:
	var marked := []
	for b in _tiles():
		if b.accessibility_description.contains("Selected"):
			marked.append(int(String(b.name).trim_prefix("Part")))
	return marked


func _details(id: int, stage: int, verb: String, name: String) -> bool:
	var detail: Label = strip.get_node("Detail")
	if not detail.is_visible_in_tree() or detail.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		return false
	var bounds := detail.get_global_rect()
	if not root.get_visible_rect().encloses(bounds) or strip.get_global_rect().intersects(bounds):
		return false
	for term in ["Stage %02d" % stage, verb, name, "#%d" % id]:
		if not detail.text.contains(term) or not _tile(id).accessibility_name.contains(term):
			return false
	return true


func _matches_inspector() -> bool:
	var expected := []
	var numbers := []
	for p in bay.inspector._actions:
		expected.append(p.id)
		var value := "%02d" % p.stage
		if not numbers.has(value):
			numbers.append(value)
		var tile := _tile(p.id)
		if not tile or tile.disabled or tile.focus_mode != Control.FOCUS_ALL:
			return false
		var spec := Catalog.get_part(p.part_id)
		var action := "Drop" if spec.specs.has("release_ns") else "Fire"
		for term in ["Stage " + value, action, spec.name, "#%d" % p.id]:
			if not tile.accessibility_name.contains(term):
				return false
		if tile.accessibility_name.contains("Off") == p.enabled:
			return false
	return numbers == _numbers() and expected == _ids()


func _visible() -> bool:
	var bounds: Rect2 = strip.get_global_rect()
	var occupied: Array[Rect2] = []
	for item in _tiles() + strip.find_children("Stage*", "Label", true, false):
		var area: Rect2 = item.get_global_rect()
		if not item.is_visible_in_tree() or not area.has_area() or not bounds.encloses(area):
			return false
		for previous in occupied:
			if area.intersects(previous):
				return false
		occupied.append(area)
	for b in _tiles():
		var box: Rect2 = b.get_global_rect().grow(-1)
		for p in [box.get_center(), box.position, box.end, Vector2(box.position.x, box.end.y), Vector2(box.end.x, box.position.y)]:
			if _move(p) != b:
				return false
	return true


# Opening Stages moves the Inspector into its own column. Keep the
# fixture over the Studio so empty pixels still exercise click-through.
func _dock_strip() -> void:
	strip.position = bay.studio.get_rect().end - strip.size - Vector2(4,0)


func _read() -> void:
	bay.rebuilt()
	bay.inspector.open_tab("Stages")
	strip.present(bench)
	await process_frame


func _spire() -> void:
	var before: Dictionary = bench.snapshot()
	await _read()
	check("spire.bounds", strip.size, Vector2(66,476))
	check("spire.order", _ids(), [7,4,5])
	check("spire.stages", _numbers(), ["00","01"])
	check("spire.first", _first_stages(), ["00"])
	check("spire.inspector", _matches_inspector(), true)
	check("spire.no_marker", _marked(), [])
	check("spire.hit", _visible(), true)
	var empty: Vector2 = strip.global_position + Vector2(26,10)
	check("spire.dock", [bay.studio.get_rect().encloses(strip.get_rect()), strip.get_rect().end], [true, bay.studio.get_rect().end - Vector2(4,0)])
	check("spire.clear", _move(empty) == bay.studio, true)
	var first := _tile(7)
	_move(first.get_global_rect().get_center())
	await process_frame
	check("spire.hover", _details(7,0,"Fire","Towline"), true)
	check("spire.order_hover", _order_hint(7, "First"), true)
	check("spire.passive", picks.is_empty() and before == bench.snapshot(), true)
	await _click(first.get_global_rect().get_center())
	check("spire.clicked", picks, [7])
	check("spire.read_only", before == bench.snapshot(), true)
	# The same signal may be integrated into Stages without firing a motor.
	bay._select(picks.back())
	bay.inspector.open_tab("Stages")
	strip.present(bench)
	_move(empty)
	first.release_focus()
	await process_frame
	check("spire.choice", [bench.selected, bay.inspector.mode, bay.inspector.get_node("Order").text], [7,"Stages","0"])
	check("spire.marker", _marked(), [7])
	check("spire.nodes", first == _tile(7) and not strip.get_node("Detail").visible, true)
	await capture("stage_strip_spire")
	first.grab_focus()
	_key(KEY_TAB)
	await process_frame
	check("spire.tab", root.gui_get_focus_owner() == _tile(4) and _details(4,1,"Fire","Kite"), true)
	check("spire.paired_motor", _order_hint(4, "After 00   ·   2 together"), true)
	check("spire.focus_separate", _marked(), [7])
	_key(KEY_DOWN)
	await process_frame
	check("spire.release_focus", root.gui_get_focus_owner() == _tile(5) and _details(5,1,"Drop","Fallow 160"), true)
	check("spire.paired_joint", _order_hint(5, "After 00   ·   2 together"), true)
	await capture("stage_strip_focus")
	await press(KEY_ENTER)
	check("spire.enter", [picks, bench.selected], [[7,5],7])
	_key(KEY_TAB,true)
	check("spire.reverse", root.gui_get_focus_owner() == _tile(4), true)
	first.grab_focus()
	_key(KEY_TAB,true)
	var owner := root.gui_get_focus_owner()
	check("spire.exit", owner != null and not strip.is_ancestor_of(owner), true)


func _busy() -> void:
	check("busy.boosters", bench.place("sprit",6,"starboard",{"symmetry":"radial","count":4,"stage":0,"mate":"port"}), true)
	check("busy.off", bench.edit(4,{"enabled":false}), true)
	check("busy.drop", bench.edit(5,{"stage":37}), true)
	var before: Dictionary = bench.snapshot()
	await _read()
	check("busy.order", _ids(), [7,8,9,10,11,4,5])
	check("busy.stages", _numbers(), ["00","01","37"])
	check("busy.inspector", _matches_inspector(), true)
	check("busy.hit", _visible(), true)
	check("busy.selection", _marked(), [5])
	var disabled := _tile(4)
	_move(disabled.get_global_rect().get_center())
	await process_frame
	check("busy.off_help", _details(4,1,"Fire","Kite") and strip.get_node("Detail").text.contains("Off"), true)
	check("busy.skip_off", not _tile(4).accessibility_name.contains("After") and _tile(5).accessibility_name.contains("After 00"), true)
	check("busy.join", _tile(7).accessibility_name.contains("First   ·   5 together"), true)
	await capture("stage_strip_busy")
	await _click(disabled.get_global_rect().get_center())
	check("busy.editable", picks, [7,5,4])
	check("busy.read_only", before == bench.snapshot(), true)
	check("busy.reorder", bench.edit(4,{"stage":0,"enabled":true}), true)
	await _read()
	check("busy.stable_focus", root.gui_get_focus_owner() == _tile(4) and _marked() == [4], true)
	check("busy.changed", _ids(), [4,7,8,9,10,11,5])
	check("busy.undo", bench.undo(), true)
	await _read()
	check("busy.restored", before == bench.snapshot() and _matches_inspector(), true)


func _long() -> void:
	var plan := Library.new().bench
	check("long.place", plan.place("sprit",6,"starboard",{"symmetry":"radial","count":18,"stage":LAST,"mate":"port"}), true)
	plan.select(6)
	var before := plan.snapshot()
	_move(Vector2(510,280))
	bay.get_node("Title").grab_focus()
	strip.present(plan)
	await process_frame
	check("long.no_theft", root.gui_get_focus_owner() == bay.get_node("Title"), true)
	check("long.exact", _ids(), [7,4,5] + range(8,26))
	check("long.high", _numbers(), ["00","01",str(LAST)])
	var heading: Label = strip.find_child("Stage%d" % LAST, true, false)
	var font := heading.get_theme_font("font")
	var points := heading.get_theme_font_size("font_size")
	var bounds: Rect2 = strip.get_global_rect()
	check("long.header_fit", heading.text.split("\n").size() > 1 and heading.size.x <= bounds.size.x
		and Array(heading.text.split("\n")).all(func(row):return font.get_string_size(row,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x <= heading.size.x), true)
	var first := _tile(7)
	var point := first.get_global_rect().get_center()
	var previous := first.global_position
	var view: Transform3D = bay.studio.camera.transform
	_move(point)
	await _click(point, MOUSE_BUTTON_WHEEL_DOWN)
	check("long.wheel", first.global_position.y < previous.y, true)
	check("long.camera", bay.studio.camera.transform == view, true)
	var scrolled := first.global_position
	strip.present(plan)
	await process_frame
	check("long.refresh", first == _tile(7) and first.global_position == scrolled, true)
	_move(Vector2(510,280))
	first.grab_focus()
	_key(KEY_END)
	await process_frame
	var last := _tile(25)
	check("long.end", root.gui_get_focus_owner() == last and bounds.encloses(last.get_global_rect()), true)
	check("long.name", _details(25,LAST,"Fire",Catalog.get_part("sprit").name), true)
	check("long.paired", _order_hint(25, "After 01   ·   18 together"), true)
	_key(KEY_HOME)
	await process_frame
	check("long.home", root.gui_get_focus_owner() == first and bounds.encloses(first.get_global_rect()), true)
	var visited := []
	for b in _tiles():
		if b != first:
			_key(KEY_TAB)
		visited.append(root.gui_get_focus_owner() == b)
	check("long.every", visited.size() == 21 and not visited.has(false), true)
	await process_frame
	check("long.last_hit", _move(last.get_global_rect().get_center()) == last, true)
	await _click(last.get_global_rect().get_center())
	check("long.pick", picks, [7,5,4,25])
	check("long.read_only", before == plan.snapshot(), true)
	plan.select(25)
	strip.present(plan)
	await process_frame
	check("long.selected", _marked() == [25] and bounds.encloses(last.get_global_rect()), true)


func _empty() -> void:
	var plan := Library.Plan.new()
	strip.present(plan)
	await process_frame
	check("empty.clear", _tiles().is_empty() and _numbers().is_empty() and not strip.get_node("Detail").visible, true)
	check("empty.no_first", _first_stages(), [])
	var point: Vector2 = strip.get_global_rect().end - Vector2(20,15)
	check("empty.surface", _move(point) == bay.studio, true)
	plan.place("pod")
	strip.present(plan)
	check("empty.no_events", _ids(), [])
	var aircraft := Library.new()
	check("aircraft.example", aircraft.example("swift"), true)
	var before := aircraft.bench.snapshot()
	strip.present(aircraft.bench)
	await process_frame
	check("aircraft.motor", _ids(), [3])
	check("aircraft.caption", _tile(3).accessibility_name.contains("Swift fan"), true)
	check("aircraft.passive", before == aircraft.bench.snapshot(), true)
	strip.present(bench)
	await process_frame
	check("empty.return", _matches_inspector() and _marked() == [5], true)


func _stage_order() -> void:
	# A clipped stack with disabled rows before the first active group, and
	# an isolated motor before the one active joint in that group.
	var plan := Library.new().bench
	check("order.setup", plan.place("sprit",6,"starboard",{"symmetry":"radial","count":18,"stage":0,"mate":"port","enabled":false})
		and plan.edit(7,{"enabled":false}) and plan.edit(4,{"enabled":false,"stage":LAST}) and plan.edit(5,{"stage":LAST}), true)
	plan.select(6)
	var before := plan.snapshot()
	_move(Vector2(510,280))
	strip.present(plan)
	await process_frame
	_tile(7).grab_focus()
	_key(KEY_END)
	await process_frame
	var heading: Label = strip.find_child("Stage%d" % LAST, true, false)
	var bounds: Rect2 = strip.get_node("Scroll").get_global_rect()
	check("order.high_first", _first_stages(), [str(LAST)])
	check("order.reveal", bounds.encloses(heading.get_global_rect()) and bounds.encloses(_tile(5).get_global_rect()), true)
	check("order.solo", _details(5,LAST,"Drop","Fallow 160") and _order_hint(5, "First"), true)
	check("order.off_sibling", not _tile(4).accessibility_name.contains("First") and not _tile(4).accessibility_name.contains("together"), true)
	check("order.passive", before == plan.snapshot(), true)
	check("order.earlier", plan.edit(4,{"enabled":true,"stage":37}), true)
	strip.present(plan)
	await process_frame
	check("order.moved", [_first_stages(), _marked()], [["37"],[4]])
	check("order.after", root.gui_get_focus_owner() == _tile(5) and _order_hint(5, "After 37"), true)
	bounds = strip.get_node("Scroll").get_global_rect()
	check("order.edit_visible", bounds.encloses(_tile(5).get_global_rect()), true)
	check("order.undo", plan.undo(), true)
	strip.present(plan)
	await process_frame
	check("order.restored", before == plan.snapshot() and _first_stages() == [str(LAST)] and _order_hint(5, "First"), true)
	bounds = strip.get_node("Scroll").get_global_rect()
	check("order.undo_visible", bounds.encloses(_tile(5).get_global_rect()), true)
	check("order.disable", plan.edit(5,{"enabled":false}), true)
	strip.present(plan)
	await process_frame
	check("order.off_only", [_numbers(),_first_stages()], [["00",str(LAST)],[]])
	check("order.off_help", _details(5,LAST,"Drop","Fallow 160") and strip.get_node("Detail").text.contains("Off")
		and not strip.get_node("Detail").text.contains("First"), true)


func run() -> void:
	var available := ResourceLoader.exists(PATH)
	check("component", available, true)
	if available:
		if DisplayServer.get_name() != "headless":
			root.size = root.content_scale_size
			DirAccess.make_dir_recursive_absolute("res://reports")
		app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
		app.slot = "user://stage-strip.json"
		root.add_child(app)
		await process_frame
		bay = app.panels.Workshop
		bench = app.session.library.bench
		await click("Workshop/Axes")
		strip = load(PATH).new()
		strip.name = "StageStrip"
		strip.selected.connect(func(id: int):picks.append(id))
		bay.add_child(strip)
		bay.studio.resized.connect(_dock_strip)
		_dock_strip()
		await _spire()
		await _busy()
		await _long()
		await _empty()
		await _stage_order()
	print("DONE ", count)
	quit(1 if failed else 0)

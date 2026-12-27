extends SceneTree
## Exercise the installed sandbox controls. No direct writes to the model,
## filter fields, picker indices, selection or studio caches.
var app
var bay
var shelf
var failed := false
var previous := {}
var first := {}
var times := []
var rendered := DisplayServer.get_name() != "headless"
var filtered := 0
var redraws := 0
var flask_mesh := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, action: String, detail: String) -> void:
	if not ok:
		if not failed:
			printerr("MISMATCH ", action, " ", detail)
		failed = true


func _open() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(app)
	bay = app.panels.Workshop
	shelf = bay.shelf
	# The shelf already connected its synchronous filter and row bindings.
	shelf.get_node("Search").text_changed.connect(func(_value): filtered = Time.get_ticks_usec())
	for row in shelf._rows:
		row.draw.connect(func(): redraws += 1)


func _click(path: String, button := MOUSE_BUTTON_LEFT) -> void:
	var node: Control = bay.get_node(path)
	_check(node.is_visible_in_tree() and not (node is BaseButton and node.disabled), path, "unavailable")
	var at := node.get_global_rect().get_center()
	if button != MOUSE_BUTTON_LEFT:
		at = node.global_position + Vector2(7, 152) # Bare strip beside the rows.
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = at
		event.pressed = down
		root.push_input(event, true)


func _key(code: Key, character := 0) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.unicode = character
		event.pressed = down
		root.push_input(event, true)


func _sample(action: String, send: Callable) -> void:
	filtered = 0
	redraws = 0
	var frame := Engine.get_process_frames()
	var start := Time.get_ticks_usec()
	send.call()
	var sample := {"action": action, "dispatch_us": Time.get_ticks_usec() - start}
	if rendered:
		await RenderingServer.frame_post_draw
		sample.post_draw_us = Time.get_ticks_usec() - start
		sample.draw_calls = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	await process_frame
	sample.frame_us = Time.get_ticks_usec() - start
	sample.frames = Engine.get_process_frames() - frame
	sample.row_draws = redraws
	if filtered:
		sample.filter_us = filtered - start
	times.append(sample)
	_observe(action)


func _observe(action: String) -> void:
	var ids := []
	var chosen := []
	var replaced := 0
	for row in shelf._rows:
		if not row.is_visible_in_tree():
			previous.erase(row.name)
			continue
		ids.append(row.part.id)
		if row.chosen:
			chosen.append(row.part.id)
		var face: int = row.get_theme_stylebox("normal").get_instance_id()
		var same := [row.part.id, row.chosen, row.pinned, row.subtitle]
		if previous.has(row.name) and previous[row.name].state == same and previous[row.name].face != face:
			replaced += 1
		previous[row.name] = {"state": same, "face": face}
	var rig = bay.studio.rig
	var meshes: Array = rig.ghosts.map(func(node): return node.mesh.resource_name)
	var state := {"query": shelf.get_node("Search").text, "category": shelf.category,
		"total": shelf.results.size(), "start": shelf.start, "ids": ids, "chosen": chosen,
		"picked": shelf.picked, "inspector": bay.inspector.choice, "preview": meshes}
	var counts := {"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"nodes": get_node_count(), "meshes": rig.library._library.size(), "restyled": replaced}
	print("TRACE ", JSON.stringify([action, state, counts]))
	var expected: Array = shelf.results.slice(shelf.start, shelf.start + shelf._rows.size()).map(func(p): return p.id)
	_check(ids == expected and chosen == ([shelf.picked] if shelf.picked in ids else []), action, "row binding")
	_check(shelf.picked == bay.inspector.choice and meshes == ([shelf.picked] if shelf.picked else []),
		action, "selection and preview disagree")
	if action.begins_with("cold."):
		first[action.get_slice(".", 1)] = state
	if action.begins_with("warm."):
		var before: Dictionary = first[action.get_slice(".", 1)]
		var detail := "expected %s, got %s" % [before.picked, state.picked] if before.picked != state.picked else "rows differ"
		_check(state == before, action, detail)
	if action.ends_with(".preview") and meshes == ["flask"]:
		var mesh: int = rig.ghosts[0].mesh.get_instance_id()
		if action == "cold.preview":
			flask_mesh = mesh
		else:
			_check(mesh == flask_mesh, action, "Flask mesh changed")


func _category(label: String) -> void:
	var picker: OptionButton = shelf.get_node("Category")
	_click("Browse/Category")
	await process_frame
	var menu := picker.get_popup()
	for i in menu.item_count:
		var at := menu.get_focused_item()
		if at >= 0 and picker.get_item_text(at) == label:
			break
		_key(KEY_DOWN)
		await process_frame
	_check(menu.visible, label, "category menu did not open")
	await _sample(label, _key.bind(KEY_ENTER))
	_check(not menu.visible and shelf.category == label, label, "category selection")


func _search(tag: String, changed: bool) -> void:
	await _sample(tag + ".focus", _click.bind("Browse/Search"))
	var prefix := ""
	for letter in "tank":
		prefix += letter
		await _sample(tag + "." + prefix, _key.bind(letter.to_upper().unicode_at(0), letter.unicode_at(0)))
		_check(filtered > 0 and shelf.get_node("Search").text == prefix, tag, "type-ahead")
	await _sample(tag + ".down", _click.bind("Browse", MOUSE_BUTTON_WHEEL_DOWN))
	_check(shelf.start == shelf._rows.size(), tag, "scroll down")
	await _sample(tag + ".up", _click.bind("Browse", MOUSE_BUTTON_WHEEL_UP))
	_check(shelf.start == 0, tag, "scroll up")
	await _sample(tag + ".preview", _click.bind("Browse/Part3" if changed else "Browse/Part0"))
	_check(shelf.picked == "flask", tag, "expected Flask")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args or args[0] not in ["vertical", "horizontal"]:
		printerr("Choose vertical or horizontal.")
		quit(2)
		return
	await process_frame
	await _sample("workshop", _open)
	if args[0] == "horizontal":
		await _sample("aircraft", _click.bind("Horizontal"))
	var plan = app.session.library.bench
	var original: Dictionary = plan.snapshot()
	var total: int = shelf.results.size()
	_check(plan.bay == args[0] and total == 504, "start", "wrong bay or catalogue")
	await _sample("anchor", _click.bind("Browse/Part1"))
	_check(shelf.picked == "drum", "anchor", "expected Drum")
	await _search("cold", false)
	await _sample("clear", _click.bind("Browse/ClearFilters"))
	_check(shelf.results.size() == total and shelf.picked == "flask", "clear", "lost Flask")
	await _category("Engines")
	await _category("Tanks")
	await _sample("other", _click.bind("Browse/Part1"))
	_check(shelf.picked == "drum", "other", "expected Drum")
	await _sample("reset", _click.bind("Browse/ClearFilters"))
	await _search("warm", "--changed" in args)
	_check(plan.snapshot() == original, "finish", "draft changed")
	if not failed:
		print("REPORT ", JSON.stringify({"engine": Engine.get_version_info().string, "os": OS.get_name(),
			"cpu": OS.get_processor_name(), "display": DisplayServer.get_name(), "rendered": rendered,
			"adapter": RenderingServer.get_video_adapter_name() if rendered else "",
			"window": [root.size.x, root.size.y], "times": times}))
	print("DONE ", args[0], " ", shelf.picked, " ", "failed" if failed else "ok")
	quit(1 if failed else 0)

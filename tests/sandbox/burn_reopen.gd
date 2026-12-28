extends "res://tests/sandbox/plan_entry.gd"
## A drawn Plan visit ends on Escape. A fresh N visit to the same draft
## must wait for its own presentation before a pointer can add that burn.


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check(id.replace("plan_entry.", "burn_reopen."), actual, expected)


func _retained(draft: Dictionary) -> bool:
	return _local() and is_same(draft, planner.editing) and _safe() and presses.is_empty() and not apply.is_pressed()


func _visit(id: String) -> void:
	var tag := "burn_reopen." + id
	var deliberate := id == "visible"
	var at := first if id == "same" else second
	if id == "outside":
		at.x = incoming.position.x - 1
	# Undo leaves the ID used by a previous Add consumed.
	before = app.session.snapshot().duplicate(true)
	requests.clear()
	presses.clear()
	await _point(first)
	await _mouse(first, true)
	check(tag + ".plan_down", _map_ready() and plan.is_hovered() and plan.is_pressed() and _safe()
		and queue.snapshot().nodes.is_empty() and queue.snapshot().previous.is_empty(), true)
	var drawn := paints
	_left(first, false)
	var draft: Dictionary = planner.editing
	await _settle()
	check(tag + ".drawn", paints > drawn and _retained(draft) and not apply.disabled, true)
	await press(KEY_ESCAPE)
	await _settle()
	await _point(first)
	check(tag + ".back", _map_ready() and plan.is_hovered() and _safe() and not apply.is_visible_in_tree()
		and is_same(draft, planner.editing) and face.has_point(at) == (id == "same")
		and incoming.has_point(at) == (id != "outside"), true)

	# Only the deliberate click waits for this N visit to draw.
	var frame := Engine.get_process_frames()
	drawn = paints
	_key_now(KEY_N)
	check(tag + ".reopened", paints == drawn and _retained(draft), true)
	if deliberate:
		await _present()
		await _point(at)
		check(tag + ".ready", paints > drawn and _retained(draft) and not apply.disabled
			and apply.is_hovered() and root.gui_get_hovered_control() == apply, true)
	elif at != first:
		var motion := InputEventMouseMotion.new()
		motion.position = at
		motion.relative = at - first
		root.push_input(motion, true)
	_left(at, true)
	var early := paints == drawn and Engine.get_process_frames() == frame
	check(tag + ".capture", [apply.is_pressed(), presses, _local(), is_same(draft, planner.editing), _safe()],
		[deliberate, ["down"] if deliberate else [], true, true, true])
	if id == "held":
		await _present()
		check(tag + ".held", paints > drawn and _retained(draft), true)
	_left(at, false)
	var same_frame := paints == drawn and Engine.get_process_frames() == frame
	check(tag + ".timing", [early, same_frame], [not deliberate, not deliberate and id != "held"])
	var activated := not apply.is_pressed() and presses.size() == 3 and presses.count("down") == 1 \
		and presses.count("up") == 1 and presses.count("apply") == 1
	check(tag + ".release", (activated and _added()) if deliberate else _retained(draft), true)
	check(tag + ".command", requests, [["add", burn]] if deliberate else [])
	await _settle()
	if id in ["early", "visible"]:
		await _picture("burn_reopen_" + id, apply)
	check(tag + ".settled", paints > drawn and (_added() if deliberate else _retained(draft)), true)
	# The shared helper clicks Undo only for the exact expected Add and
	# checks the entire workshop, including the next ID, before returning.
	await _return_to_pin(tag)
	if deliberate:
		check(tag + ".undo", requests, [["add", burn], ["undo", {}]])


func run() -> void:
	check("burn_reopen.start", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	DirAccess.make_dir_recursive_absolute("res://reports")
	var ready := await _prepare()
	check("burn_reopen.overlap", ready and first == Vector2(902, 435) and second == Vector2(900, 435), true)
	if ready:
		for id in ["early", "held", "same", "outside", "visible"]:
			await _visit(id)
	print("DONE ", count)
	quit(1 if failed else 0)

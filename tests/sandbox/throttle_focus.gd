extends "res://tests/flyline_ui.gd"
## Focus is harmless. A real slider step or an explicit button can take over.
var slider: HSlider
var requests := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("throttle_focus." + id, actual, expected)


func _edge(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.position = at
	event.pressed = down
	root.push_input(event, true)


func _start(tag: String, demand: float, waiting := false) -> void:
	var shop := Workshop.new()
	line = shop.line
	requests.clear()
	check(tag + ".launch", shop.rollout() and line.command("throttle", demand), true)
	if waiting:
		var node := {"epoch_s": 60.0, "forward_mps": 0.0, "outward_mps": 100.0, "normal_mps": 0.0}
		check(tag + ".arm", line.command("stage") and line.burn("add", node) and line.burn("arm"), true)
	else:
		check(tag + ".guide", line.guide(150000.0), true)
	app.present(shop)
	await process_frame
	check(tag + ".ready", [line.control_owner(), line.active().state.controls.throttle, app.rate,
		slider.is_visible_in_tree(), slider.editable, requests.is_empty()],
		["burn" if waiting else "ascent", demand, 0.0, true, true, true])


func _endpoint(tag: String, demand: float, waiting := false) -> void:
	await _start(tag, demand, waiting)
	# A command between two stops must survive unchanged, including its low bits.
	var high := demand > 0.5
	var at := slider.get_global_rect().get_center()
	at.x += (slider.size.x * 0.5 - 1.0) * (1 if high else -1)
	check(tag + ".shown", [slider.value, slider.step], [1.0 if high else 0.0, 0.001])
	var before: Dictionary = line.snapshot().duplicate(true)
	var plan := line.burns().snapshot().duplicate(true)
	_edge(at, true)
	check(tag + ".down", [slider.has_focus(), requests.is_empty(), line.snapshot() == before],
		[true, true, true])
	await process_frame
	_edge(at, false)
	await process_frame
	check(tag + ".up", [slider.has_focus(), requests.is_empty(), line.snapshot() == before,
		line.burns().snapshot() == plan, line.active().state.controls.throttle], [true, true, true, true, demand])
	# One real key step can still round to the same whole percent.
	requests.clear()
	await press(KEY_LEFT if high else KEY_RIGHT)
	var next := 0.999 if high else 0.001
	check(tag + ".step", [requests, slider.value, line.active().state.controls.throttle,
		line.control_owner(), line.clock_s], [[["throttle", next]], next, next, "manual", 0.0])
	if waiting:
		var draft := line.burns().snapshot()
		check(tag + ".disarm", [plan.status, draft.status, draft.nodes, draft.history],
			["Armed", "Draft", plan.nodes, []])


func _explicit() -> void:
	await _start("cut", 0.0)
	await click("Power/Cut")
	check("cut.explicit", [requests, line.control_owner()], [[["cut", 0.0]], "manual"])
	await _start("full", 1.0)
	await click("Power/Full")
	check("full.explicit", [requests, line.control_owner()], [[["throttle", 1.0]], "manual"])


func _interior() -> void:
	await _start("middle", 0.0)
	var at := slider.get_global_rect().get_center()
	_edge(at, true)
	var value := slider.value
	check("middle.seek", value > 0.0 and value < 1.0 and requests == [["throttle", value]]
		and line.active().state.controls.throttle == value and line.control_owner() == "manual", true)
	_edge(at, false)
	# Seek to the same pixel again after re-engaging the pilot.
	await _start("repeat", value)
	var before: Dictionary = line.snapshot().duplicate(true)
	_edge(at, true)
	_edge(at, false)
	await process_frame
	check("middle.repeat", slider.has_focus() and requests.is_empty() and line.snapshot() == before, true)


func run() -> void:
	app = Deck.new()
	root.add_child(app)
	await process_frame
	slider = app.get_node("Power/Throttle")
	app.get_node("Power").request.connect(func(key, value): requests.append([key, value]))
	await _endpoint("zero", 0.0)
	await _endpoint("armed", 0.0, true)
	await _endpoint("low", 0.0004)
	await _endpoint("high", 0.9999)
	await _explicit()
	await _interior()
	app.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)

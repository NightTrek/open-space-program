extends SceneTree
## Instrument the real editor through its controls. The view adapter below is
## only used on independent checkouts that predate the host's integration.

const Bay = preload("res://client/bay/view.gd")
const Layout = preload("res://client/bay/layout.gd")
const Yard = preload("res://core/yard/yard.gd")
const Editor = preload("res://client/yard/yard.gd")

var checks := 0
var failures := 0
var editor: Editor
var bay: Bay
var launches: Array
var revisions: Array
var integrated := false
var _visits := {}


func _initialize() -> void:
	run.call_deferred()


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	checks += 1
	if not ok:
		failures += 1
	print("CASE ", JSON.stringify({"id": "BAY." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": 0.0}))


func button(at: Vector2, code: MouseButton, down: bool, twice := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = code
	event.pressed = down
	event.double_click = twice
	root.push_input(event, true)


func click(at: Vector2, code := MOUSE_BUTTON_LEFT, twice := false) -> void:
	button(at, code, true, twice)
	button(at, code, false)
	await process_frame


func drag(at: Vector2, change: Vector2, code := MOUSE_BUTTON_LEFT) -> void:
	button(at, code, true)
	var event := InputEventMouseMotion.new()
	event.position = at + change
	event.relative = change
	event.button_mask = 1 << (code - 1)
	root.push_input(event, true)
	button(event.position, code, false)
	await process_frame


func control(id: String) -> void:
	var node := editor.get_node(id) as Control
	await click(node.get_global_rect().get_center())
	if not integrated:
		update_bay()


func capture(id: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("png." + id, frame.save_png("res://reports/bay-" + id + ".png"), OK)
	var bright := 0
	var dark := 0
	var colors := {}
	var centre: Vector2i = Vector2i(bay.get_global_rect().get_center())
	for y in range(centre.y - 180, centre.y + 180, 3):
		for x in range(centre.x - 156, centre.x + 156, 3):
			var color := frame.get_pixel(x, y)
			if color.get_luminance() > 0.39:
				bright += 1
			if color.get_luminance() < 0.21:
				dark += 1
			colors[color.to_rgba32() >> 8] = true
	check("sun." + id, bright > 100, true)
	check("shade." + id, dark > 100, true)
	check("detail." + id, colors.size() > 300, true)


func calculations() -> void:
	var draft := Yard.default_design()
	var original := draft.duplicate(true)
	var joined := Layout.arrange(draft, false)
	var apart := Layout.arrange(draft, true)
	check("readonly", draft == original, true)
	check("pieces", joined.parts.size(), 5)
	check("order", [joined.parts[0].id, joined.parts[1].id, joined.parts[-1].id],
		["towline", "cask", "filters"])
	check("wet", joined.wet_kg, Yard.stats(draft).wet_kg)
	check("dry", joined.dry_kg, Yard.stats(draft).dry_kg)
	check("centre", joined.wet_m > 0 and joined.wet_m < joined.length_m, true)
	check("centres.fixed", joined.wet_m == apart.wet_m and joined.dry_m == apart.dry_m, true)
	check("spread.length", apart.span_m > joined.span_m, true)
	check("spread.mass", apart.wet_kg, joined.wet_kg)
	check("mounts", joined.mounts.size(), 2)
	var expected := 7400.0 * 480000.0 / 30400.0
	check("mount.load", is_equal_approx(joined.mounts[0].force_n, expected), true)
	check("mount.pressure", is_equal_approx(joined.mounts[0].pressure_pa, expected / 8.0), true)
	var empty := Layout.arrange(Yard.preset(2), true)
	check("empty", [empty.wet_kg, empty.parts.size(), empty.mounts.size()], [700.0, 1, 0])
	var coverage := {}
	for tid in Yard.TANKS:
		for eid in Yard.ENGINES:
			var test := Yard.preset(2)
			test.stages = [Yard.make_stage(73, eid, tid)]
			var plan := Layout.arrange(test, false)
			var engine: Dictionary = plan.parts[0]
			var tank: Dictionary = plan.parts[1]
			if engine.id == eid and tank.id == tid and engine.serial == 73 and tank.serial == 73 and \
					plan.wet_kg == Yard.stats(test).wet_kg and engine.base_m + engine.height_m == tank.base_m:
				coverage[eid + tid] = true
	check("catalogue", coverage.size(), Yard.ENGINES.size() * Yard.TANKS.size())


func update_bay() -> void:
	bay.present(editor.design(), editor._model.selected, editor._spread)


func connect_editor() -> void:
	editor = Editor.new()
	editor.launch_requested.connect(func(data: Dictionary): launches.append(data))
	editor.design_changed.connect(func(data: Dictionary): revisions.append(data))
	root.add_child(editor)
	for child in editor.get_children():
		if child is Bay:
			bay = child
			integrated = true
			return
	bay = Bay.new()
	bay.name = "Bay"
	editor.add_child(bay)
	bay.stage_selected.connect(func(index: int):
		editor._select(index)
		update_bay())
	bay.edit_requested.connect(func(action: String):
		editor._press(action)
		update_bay())
	update_bay()


func menu(id: String) -> void:
	var b: Button = bay.buttons[id]
	_visits[id] = _visits.get(id, 0) + 1
	check("visible." + id + "." + str(_visits[id]), b.is_visible_in_tree() and not b.disabled, true)
	await click(b.get_global_rect().get_center())


func gestures() -> void:
	var centre := bay.get_global_rect().get_center()
	var start := bay.camera.transform
	var position := bay.selected
	await drag(centre, Vector2(114, -33))
	check("orbit", not bay.camera.basis.is_equal_approx(start.basis), true)
	check("orbit.selection", bay.selected, position)
	var after := bay.camera.transform
	await drag(centre, Vector2(2, 45), MOUSE_BUTTON_MIDDLE)
	check("pan", not bay.camera.position.is_equal_approx(after.origin), true)
	await click(centre, MOUSE_BUTTON_WHEEL_UP)
	check("dolly", bay.zoom_factor < 1, true)
	await click(centre, MOUSE_BUTTON_LEFT, true)
	check("reset", bay.camera.transform.is_equal_approx(start), true)
	await click(Vector2(1020, 628), MOUSE_BUTTON_WHEEL_UP)
	check("bounds", bay.camera.transform.is_equal_approx(start), true)
	bay.hide()
	await click(centre, MOUSE_BUTTON_WHEEL_UP)
	bay.show()
	check("hidden", bay.camera.transform.is_equal_approx(start), true)
	check("gestures.readonly", revisions.is_empty(), true)


func run() -> void:
	calculations()
	connect_editor()
	await process_frame
	await process_frame
	check("rect", bay.get_rect() == Rect2(320, 143, 534, 531), true)
	check("default", bay.selected, 0)
	await capture("yard")
	await gestures()
	await click(Vector2(586, 301))
	check("second", editor._model.selected, 1)
	check("part", bay.kind, "Tank")
	await menu("Next")
	check("replace", editor.design().stages[1].tank_id, "cask")
	check("edit.once", revisions.size(), 1)
	await control("Undo")
	check("undo", editor.design(), Yard.default_design())
	await control("Spread")
	check("separate", bay.spread, true)
	await capture("separate")
	await click(bay.part_point(0, "Engine"))
	check("engine", bay.kind, "Engine")
	check("first", editor._model.selected, 0)
	await menu("Next")
	check("engine.replace", editor.design().stages[0].engine_id, "anchor")
	await menu("Focus")
	check("focus", bay.focused, true)
	await capture("engine")
	await menu("Fit")
	await menu("Mass")
	check("mass.overlay", bay.overlay, "Mass")
	await capture("balance")
	await menu("Loads")
	check("loads.overlay", bay.overlay, "Loads")
	await menu("Expand")
	check("expanded", bay.expanded and bay.get_rect() == Rect2(0, 72, 1280, 728), true)
	await capture("loads")
	await menu("Insert")
	check("insert", editor.design().stages.size(), 3)
	check("connection", editor.design().stages[1].serial, 3)
	await menu("Spread")
	check("join", bay.spread, false)
	await menu("Loads")
	await click(bay.part_point(-1, "Payload"))
	check("pod", bay.kind, "Payload")
	await menu("Next")
	check("payload", editor.design().cargo_id, "survey")
	await menu("Focus")
	await capture("payload")
	await menu("Fit")
	await drag(bay.get_global_rect().get_center(), Vector2(194, -61))
	await capture("walkaround")
	await click(bay.part_point(1, "Tank"))
	check("angled.tank", [editor._model.selected, bay.kind], [1, "Tank"])
	var before := editor.design()
	await menu("Prev")
	check("angled.edit", editor.design().stages[1].tank_id, "flask")
	check("angled.neighbour", editor.design().stages[2], before.stages[2])
	await click(bay.part_point(0, "Engine"))
	check("angled.engine", [editor._model.selected, bay.kind], [0, "Engine"])
	await menu("Expand")
	check("compact", not bay.expanded, true)
	var draft := editor.design()
	await control("Launch")
	check("launch", launches, [draft])
	await control("Blank")
	check("bare", bay.selected == -1 and bay.kind == "Payload", true)
	await menu("Insert")
	check("rebuild", editor.design().stages.size(), 1)
	check("frozen", launches[0], draft)
	for i in 6:
		await control("AddStage")
	check("long", bay.layout.parts.size(), 15)
	await control("Earlier")
	check("serial", bay.layout.parts[10].serial, 7)
	await control("Preset1")
	await menu("Fit")
	await capture("petrel")
	print("DONE ", checks)
	quit(1 if failures else 0)

extends SceneTree
## Actual pointer and key events pass through the service desk.
const PanelView = preload("res://client/service/panel.gd")
const Schedule = preload("res://core/service/schedule.gd")
const Fleet = preload("res://core/program/fleet.gd")
const Yard = preload("res://core/yard/yard.gd")
var world := Fleet.new()
var book := Schedule.new()
var panel: PanelView
var count := 0
var failed := 0
var requested_desk := false
var actions := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	if not ok:
		failed += 1
	count += 1
	print("CASE ", JSON.stringify({"id": "SERVICE_UI." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": 0.0}))


func _initialize() -> void:
	run.call_deferred()


func _apply(action: String, args: Dictionary) -> void:
	actions.append([action, args.duplicate(true)])
	book.command(world, action, args)
	panel.present(world, book)
	panel.set_notice(book.reason)


func _step(seconds: float) -> void:
	book.advance(world, seconds, world.advance)
	panel.present(world, book)
	panel.set_notice(book.reason)


func mount() -> void:
	if panel:
		panel.free()
	panel = PanelView.new()
	panel.command.connect(_apply)
	panel.advance.connect(_step)
	panel.desk.connect(func(): requested_desk = true)
	panel.present(world, book)
	root.add_child(panel)
	await process_frame


func click(id: String, button := MOUSE_BUTTON_LEFT) -> void:
	var node: Control = panel.get_node(id)
	if not node.is_visible_in_tree() or (node is BaseButton and node.disabled):
		check("unavailable." + id, false, true)
		return
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.pressed = down
		e.position = node.get_global_rect().get_center()
		e.button_index = button
		root.push_input(e, true)
	await process_frame


func key(code: Key, control := false, unicode := 0) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.unicode = unicode
		e.pressed = down
		e.ctrl_pressed = control
		root.push_input(e, true)


func type_value(id: String, value: String) -> void:
	await click(id)
	key(KEY_A, true)
	key(KEY_BACKSPACE)
	for i in value.length():
		key(value.to_upper().unicode_at(i), false, value.unicode_at(i))
	await process_frame


func inspect(tag: String) -> void:
	await process_frame
	var seen := []
	var problems := []
	for child in panel.get_children():
		if not child is Control or not child.is_visible_in_tree():
			continue
		var rect: Rect2 = child.get_global_rect()
		if not Rect2(0, 72, 1280, 728).encloses(rect):
			problems.append(child.name)
		if child.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		for other in seen:
			if rect.intersects(other.get_global_rect()):
				problems.append(str(other.name) + "/" + str(child.name))
		seen.append(child)
	check("layout." + tag, problems, [])
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("png." + tag, frame.save_png("res://reports/service-" + tag + ".png"), OK)
	for band in 3:
		var white := 0
		var start: int = [30, 320, 850][band]
		var finish: int = [286, 825, 1250][band]
		for x in range(start, finish, 2):
			for y in range(160, 760, 2):
				white += int(frame.get_pixel(x, y).get_luminance() > 0.58)
		check("paint." + tag + "." + str(band), white > 120, true)


func run() -> void:
	await mount()
	await click("Apply")
	check("no_phantom", book.state.routes.size(), 0)
	check("need_ship", not panel.get_node("Notice").text.is_empty(), true)
	await inspect("empty")
	var empty := Yard.default_design()
	empty.cargo_id = "empty"
	empty.payload_kg = Yard.POD_KG
	world.add(empty)
	world.add(empty)
	world.selected = 0
	panel.present(world, book)
	await click("New")
	check("selected", panel.draft.tag, "flight-1")
	await click("Vehicle")
	check("next_vehicle", panel.draft.tag, "flight-2")
	await click("Vehicle", MOUSE_BUTTON_RIGHT)
	check("previous_vehicle", panel.draft.tag, "flight-1")
	await click("Destination")
	check("next_destination", panel.draft.destination != "loom", true)
	await click("Destination", MOUSE_BUTTON_RIGHT)
	check("destination", panel.draft.destination, "loom")
	await type_value("Name", "Tern supply")
	await type_value("Amount", "120.125")
	await type_value("Price", "2")
	await type_value("Repeat", "3600")
	await type_value("Window", "120")
	await type_value("Deadline", "3000")
	await type_value("Budget", "400")
	await click("Partial")
	await inspect("terms")
	await click("Apply")
	check("request", actions[-1][0], "create")
	check("selection", panel.line_id, "line-1")
	var line: Dictionary = book.state.routes["line-1"]
	check("name", line.terms.name, "Tern supply")
	check("integer_grams", line.terms.grams, 120125)
	check("integer_quote", line.held_mcr, 240250)
	check("customer_cash", world.exchange.state.balance_mcr.loom, 5759750)
	check("exact_only", line.terms.partial, false)
	check("budget", line.terms.budget_mcr, 400000)
	check("source_stock", world.exchange.available_g("cairn", "filters"), 139875)
	await inspect("reserved")
	await type_value("Amount", "110.5")
	panel.present(world, book)
	check("no_typing_reset", panel.get_node("Amount").text, "110.5")
	await click("Apply")
	check("next_only", line.terms.grams, 110500)
	check("old_contract", book.state.runs["trip-1"].terms.grams, 120125)
	await click("NextEvent")
	check("scheduled_time", world.clock_s, 60.0)
	check("real_mass", world.exchange.cargo_g("flight-1"), 120125)
	check("other_empty", world.exchange.cargo_g("flight-2"), 0)
	var next := Schedule.new()
	check("resume", next.restore(JSON.parse_string(JSON.stringify(book.snapshot(), "", true, true)), world), true)
	book = next
	await mount()
	check("resume_line", panel.line_id, "line-1")
	check("resume_trip", panel.trip_id, "trip-1")
	await click("Pause")
	check("future_paused", book.state.routes["line-1"].enabled, false)
	await type_value("JumpSpan", "121")
	await click("Jump")
	check("missed", book.state.runs["trip-1"].status, "missed")
	check("refund", world.exchange.state.balance_mcr.loom, 6000000)
	check("unsold_aboard", world.exchange.free_cargo_g("flight-1"), 120125)
	await inspect("missed")
	await click("Pause")
	check("running", book.state.routes["line-1"].enabled, true)
	await click("New")
	await click("Vehicle")
	await type_value("Amount", "50")
	await click("Apply")
	check("second", panel.line_id, "line-2")
	check("second_trip", panel.trip_id, "trip-2")
	await click("Cancel")
	check("cancel", book.state.runs["trip-2"].status, "cancelled")
	check("cash", world.exchange.totals().escrow_mcr, 0)
	await click("Line0")
	check("first_again", panel.line_id, "line-1")
	await click("Older")
	check("history", panel.history_page > 0, true)
	await click("Newer")
	check("latest", panel.history_page, 0)
	await type_value("Price", "1.5")
	await click("Apply")
	check("bad_rate", not panel.get_node("Notice").text.is_empty(), true)
	check("old_rate", book.state.routes["line-1"].terms.price_mcr_g, 2)
	await click("Reset")
	check("reset", panel.get_node("Price").text, "2")
	await click("Close")
	check("closed", book.state.routes["line-1"].enabled, false)
	if world.has_method("create_plane"):
		await island()
	await click("Desk")
	check("desk", requested_desk, true)
	print("DONE ", count)
	quit(1 if failed else 0)


func island() -> void:
	world.create_plane("empty", "cairn", "shoal")
	panel.present(world, book)
	await click("New")
	await click("Vehicle", MOUSE_BUTTON_RIGHT)
	check("air", panel.draft.tag, "air-1")
	check("customer", panel.draft.destination, "shoal")
	await click("Guidance")
	await click("Apply")
	check("air_opt_in", book.has_delegate(), true)
	await click("NextEvent")
	check("air_control", book.controller("air-1"), "line-3")
	await inspect("delegated")
	await click("Takeover")
	check("air_override", book.controller("air-1"), "")
	check("air_model", world.aircraft[0].state.mode, "manual")
	check("air_conserved", world.exchange.cargo_g("air-1"), 100000)

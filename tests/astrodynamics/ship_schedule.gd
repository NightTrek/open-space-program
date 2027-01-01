extends "res://tests/astrodynamics/orbital_atlas.gd"
## The Transfer tab reports the ship's orders even when the chart shows only one.
const BAND := Rect2i(942, 279, 307, 190) # Between Find and Review.
var tab: Button
var review: Button
var plan: Button


# Read the same drawing instructions headlessly, as in capture_readout.
class Readout:
	extends "res://client/atlas/console.gd"
	var words := []
	var notes := []
	var boxes: Array[Rect2] = []
	var fits := true

	func _init() -> void:
		for control in [_picker, _event, _ruler, _transfer_clock, _elements]:
			add_child(control)

	func _text(x: float, y: float, copy: String, px := 14, _color := UI.TEXT, width := -1.0, right := false) -> void:
		if y == 186: # Capture altitude and Earliest delay fields.
			return
		words.append(copy)
		var font := ThemeDB.fallback_font
		var length := font.get_string_size(copy, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var left := x + width - length if right else x
		var box := Rect2(left, y - font.get_ascent(px), length, font.get_height(px))
		fits = fits and (width < 0 or length <= width) and Rect2(BAND).encloses(box)
		for other in boxes:
			fits = fits and not box.intersects(other)
		boxes.append(box)

	func _note(y: float, copy: String, tint := UI.SUB, _lines := 2) -> void:
		notes.append(copy)
		_text(944, y, copy, 13, tint, WIDTH - 2)


func _read() -> Readout:
	var panel := Readout.new()
	panel.atlas = atlas
	panel._transfer_view()
	return panel


func _route(copy: String) -> bool:
	return "review" in copy.to_lower() and RegEx.create_from_string("(?is)\\bEsc(?:ape)?\\b.*\\bN\\b").search(copy) != null


func _scheduled(tag: String, armed: bool, total: int) -> void:
	var state := "Armed" if armed else "Not armed"
	check(tag + ".transfer", atlas.console.section == "Transfer" and tab.button_pressed and tab.text == "Transfer"
		and tab.accessibility_name in ["", "Transfer"] and not atlas.solution, true)
	check(tag + ".queue", [atlas.reading.armed, atlas.reading.nodes.size()], [armed, total])
	var panel := _read()
	check(tag + ".readings", panel.words.slice(0, 4), ["Ship schedule", state, "Burns remaining", str(total)])
	check(tag + ".hint", panel.notes.size() == 1 and _route(panel.notes[0]) and "\n" not in panel.notes[0]
		and panel.words.size() == 5 and panel.fits, true)
	panel.free()
	var speech := tab.accessibility_description.to_lower()
	var numbers := RegEx.create_from_string("\\b\\d+\\b").search_all(speech)
	var statuses := RegEx.create_from_string("\\b(?:not )?armed\\b").search_all(speech)
	check(tag + ".description", "ship schedule" in speech and "burn" in speech and "remaining" in speech
		and statuses.size() == 1 and statuses[0].get_string() == state.to_lower()
		and numbers.size() == 1 and numbers[0].get_string() == str(total) and _route(speech), true)
	check(tag + ".actions", review.is_visible_in_tree() and review.disabled and review.text == "Review burns"
		and review.accessibility_description == review.tooltip_text and "proposed burns" in review.tooltip_text
		and not plan.disabled and "Plan burn" in plan.text and plan.accessibility_description.is_empty()
		and not atlas.console.get_node("Find").disabled and atlas.console.get_node("Refine").disabled, true)


func _picture(tag: String) -> PackedByteArray:
	if DisplayServer.get_name() == "headless":
		return PackedByteArray()
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("png." + tag, frame.save_png("res://reports/ship_schedule_" + tag + ".png"), OK)
	return frame.get_region(Rect2i(Vector2i(atlas.console.global_position) + BAND.position, BAND.size)).get_data()


func _run() -> void:
	var ship := vehicle(1750000.0, 0.0)
	var before := ship.snapshot()
	var queue := Queue.new()
	var nodes := []
	for epoch in [480.0, 1440.0, 2280.0]:
		nodes.append({"epoch_s": epoch, "forward_mps": 1.0, "outward_mps": 0.0, "normal_mps": 0.0})
	check("schedule.setup", queue.command(ship, "replace", {"nodes": nodes}), true)
	var draft := queue.snapshot()
	atlas = Atlas.new()
	atlas.position = Vector2(0, 76)
	root.add_child(atlas)
	atlas.plan_requested.connect(func(_epoch, _peer): receipts.append("plan"))
	atlas.proposal_requested.connect(func(_offer): receipts.append("review"))
	atlas.advance.connect(func(_time): receipts.append("advance"))
	atlas.play_requested.connect(func(_on): receipts.append("play"))
	atlas.back.connect(func(): receipts.append("back"))
	atlas.present(ship, [], 420.0, queue, false)
	await process_frame
	tab = atlas.console.get_node("Transfer")
	review = atlas.console.get_node("Review")
	plan = atlas.console.get_node("Plan")
	await type_number("Span", "1200")
	await click("Ruler")
	await click("Transfer")
	await type_number("Earliest", "0.0")
	await click("Target")
	move(Vector2(900, 705))
	check("schedule.hidden", tab.accessibility_description, "")
	for code in [KEY_TAB, KEY_ENTER]:
		for down in [true, false]:
			var event := InputEventKey.new()
			event.keycode = code
			event.pressed = down
			root.push_input(event, true)
			await process_frame
	var pictures := []
	var armed := {}
	for tag in ["draft", "armed"]:
		if tag == "armed":
			check("schedule.arm", queue.command(ship, "arm"), true)
			armed = queue.snapshot()
			atlas.present(ship, [], 420.0, queue, false)
			await process_frame
		var state := queue.view(ship)
		check("schedule." + tag + ".forecast", atlas.reading == state and state.nodes == draft.nodes
			and atlas.proposed.burns.size() == 1 and atlas.selects_body("skein"), true)
		check("schedule." + tag + ".focus", tab.has_focus(true) and atlas.pinned and atlas.cursor_s == 600.0
			and atlas.console.get_node("Earliest").text == "0.0", true)
		_scheduled("schedule." + tag, tag == "armed", 3)
		pictures.append(await _picture(tag))
		if tag == "draft":
			check("schedule.draft.unchanged", queue.snapshot() == draft, true)
	if DisplayServer.get_name() != "headless":
		check("schedule.visible", not pictures[0].is_empty() and pictures[0] != pictures[1], true)

	# A real two-burn offer takes precedence. A new destination retires it.
	await click("Find")
	var offer := _read()
	check("schedule.offer", atlas.solution.get("nodes", []).size() == 2 and "Required Δv" in offer.words
		and "Ship schedule" not in offer.words and offer.notes.is_empty() and tab.accessibility_description.is_empty(), true)
	offer.free()
	var review_help := ("Review 2 burns to Skein in the burn planner. Only “Use both burns” replaces the schedule.\n"
		+ "Enter reviews the burns. Space resumes flight and clears the proposal.")
	var plan_help := "N opens a single new burn at the pin. The transfer proposal stays unchanged."
	check("schedule.offer.actions", not review.disabled and review.text == "Review 2 burns"
		and review.accessibility_description == review_help and review.tooltip_text == review_help
		and not plan.disabled and plan.text == "New single burn at pin   N"
		and plan.accessibility_description == plan_help and plan.tooltip_text == plan_help, true)
	var arrival: float = atlas.cursor_s
	atlas.choose_target("orra")
	check("schedule.target.pin", atlas.selects_body("orra") and atlas.pinned and atlas.cursor_s == arrival, true)
	_scheduled("schedule.target", true, 3)

	var other := vehicle(1830000.0, 0.0)
	var other_before := other.snapshot()
	var second := Queue.new()
	check("schedule.other.setup", second.command(other, "replace", {"nodes": [nodes.front()]}), true)
	var single := second.snapshot()
	atlas.present(other, [], 420.0, second, false)
	_scheduled("schedule.other", false, 1)
	check("schedule.other.unchanged", atlas.ship == other and second.snapshot() == single, true)
	check("schedule.clear", second.command(other, "clear"), true)
	var empty := second.snapshot()
	atlas.present(other, [], 420.0, second, false)
	_setup_help("empty")
	atlas.present(other, [], 420.0, null, false)
	_setup_help("unavailable")
	check("schedule.passive", queue.snapshot() == armed and second.snapshot() == empty
		and ship.snapshot() == before and other.snapshot() == other_before and receipts.is_empty()
		and atlas.clock_s == 420.0 and not atlas.running, true)
	atlas.free()
	print("DONE ", count)
	quit(1 if failed else 0)


func _setup_help(tag: String) -> void:
	var panel := _read()
	check("schedule." + tag, panel.notes.size() == 2 and "Choose a destination" in panel.notes[0]
		and "Fly a rehearsal" in panel.notes[1] and "Ship schedule" not in panel.words
		and tab.accessibility_description.is_empty() and plan.disabled == (tag == "unavailable"), true)
	panel.free()

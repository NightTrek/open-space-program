extends "res://tests/cruise_day.gd"
## Atlas can offer several impulses while the pin still names a single
## instant. Exercise both ways into the real planner without adopting a burn.
const UI = preload("res://client/program/palette.gd")
const ROUTES := "Range/Atlas/Routes/"
var review: Button
var plan: Button
var flight: Dictionary
var schedule: Dictionary


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("review." + id, actual, expected)


func _passive(tag: String) -> void:
	check(tag + ".clock", [line.clock_s, line.active().state.tick, deck.rate, deck.busy()], [420.0, 50400, 0.0, false])
	check(tag + ".schedule", not line.burns().active() and line.burns().snapshot() == schedule, true)
	check(tag + ".flight", line.snapshot() == flight, true)


func _fits(button: Button) -> bool:
	var font := button.get_theme_font("font")
	var px := button.get_theme_font_size("font_size")
	var need := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	need += button.get_theme_stylebox("normal").get_minimum_size()
	return need.x <= button.size.x and need.y <= button.size.y \
		and Rect2(926, 138, 340, 648).encloses(button.get_global_rect())


func _face(button: Button, fill: Color, ink: Color) -> bool:
	var style := button.get_theme_stylebox("normal") as StyleBoxFlat
	return not button.flat and style and style.bg_color == fill and button.get_theme_color("font_color") == ink


func _review_keys(tag: String, enabled: bool) -> void:
	# Space runs the live clock even on a focused Review button.
	var words := ["Enter", "Space", "clears", "proposal"]
	for field in ["tooltip_text", "accessibility_description"]:
		var hint: String = review.get(field)
		check(tag + ".keys." + field, words.all(func(word): return hint.contains(word) == enabled), true)


func _empty(tag: String) -> void:
	check(tag + ".empty", atlas.solution.is_empty() and review.is_visible_in_tree() and review.disabled, true)
	check(tag + ".inactive", review.text, "Review burns")
	check(tag + ".single", _face(plan, UI.PRIMARY, UI.DARK) and plan.text.contains("Plan burn"), true)
	for button in [review, plan]:
		var speech: String = button.accessibility_name + button.accessibility_description + button.tooltip_text
		check(tag + "." + button.name, not speech.contains("Orra") and not speech.contains("Skein")
			and not speech.contains("3 burns") and not speech.contains("2 burns"), true)
	_review_keys(tag, false)


func _offer(tag: String, destination: String, burns: int) -> void:
	check(tag + ".ready", atlas.solution.get("ok", false) and atlas.pinned and not atlas.working()
		and atlas.solution.get("destination") == destination and atlas.solution.get("nodes", []).size() == burns, true)
	check(tag + ".enabled", review.is_visible_in_tree() and not review.disabled
		and plan.is_visible_in_tree() and not plan.disabled, true)
	check(tag + ".review", review.text, "Review %d burns" % burns)
	check(tag + ".primary", _face(review, UI.PRIMARY, UI.DARK), true)
	check(tag + ".secondary", _face(plan, UI.EDGE, UI.TEXT), true)
	check(tag + ".single", plan.text.contains("single burn") and plan.text.contains("pin") and plan.text.contains("N"), true)
	for button in [review, plan]:
		check(tag + ".name." + button.name, button.accessibility_name.is_empty() or button.accessibility_name == button.text, true)
		check(tag + ".fit." + button.name, _fits(button), true)
	check(tag + ".separate", not review.get_rect().intersects(atlas.console.get_node("Refine").get_rect())
		and not plan.get_rect().intersects(atlas.console.get_node("Events").get_rect()), true)
	for field in ["tooltip_text", "accessibility_description"]:
		var batch: String = review.get(field)
		var single: String = plan.get(field)
		check(tag + ".review." + field, batch.contains("%d burns" % burns) and batch.contains(destination.capitalize())
			and batch.contains("schedule") and batch.contains("Use"), true)
		check(tag + ".single." + field, single.contains("single") and single.contains("pin") and single.contains("N"), true)
	_review_keys(tag, true)


func _interrupt() -> void:
	# Hold the same simulation epoch through start and cancellation. The
	# worker publishes its result only on a later frame.
	var original: Dictionary = atlas.solution.duplicate(true)
	_tap(PANEL + "Refine")
	check("busy.locked", atlas.working() and review.disabled and not _face(review, UI.PRIMARY, UI.DARK), true)
	_review_keys("busy", false)
	_tap(PANEL + "Review")
	check("busy.still_here", deck.pages.current == atlas and atlas.is_visible_in_tree(), true)
	_tap(PANEL + "Refine")
	await process_frame
	check("busy.cancel", not atlas.working() and atlas.solution == original and not review.disabled, true)
	_passive("busy")


func _enter_review() -> void:
	var seen := []
	while not review.has_focus(true) and root.gui_get_focus_owner() not in seen:
		seen.append(root.gui_get_focus_owner())
		await press(KEY_TAB)
	check("keys.reachable", review.has_focus(true), true)
	var focus := review.get_theme_stylebox("focus") as StyleBoxFlat
	check("keys.visible", focus and focus.border_width_top >= 2 and focus.border_color == UI.DARK, true)
	if review.has_focus(true):
		await inspect("review_keys")
		await press(KEY_ENTER)


func _commands(nodes: Array) -> Array:
	# The planner assigns temporary IDs. Compare the complete commands in order.
	return nodes.map(func(n): return [n.epoch_s, n.forward_mps, n.outward_mps, n.normal_mps])


func _visit(tag: String, single: bool, keys: bool) -> void:
	var proposal: Dictionary = atlas.solution.duplicate(true)
	var delay: float = atlas.cursor_s
	if single and keys:
		await press(KEY_N)
	elif not single and keys:
		await _enter_review()
	else:
		await click(PANEL + ("Plan" if single else "Review"))
	planner = deck.get_node_or_null("Planner")
	check(tag + ".opened", planner and planner.is_visible_in_tree() and deck.pages.current == planner and not atlas.visible, true)
	if not planner or not planner.visible:
		return
	await _wait()
	if single:
		check(tag + ".draft", planner.dirty and planner.solution.is_empty() and planner.proposed() == [planner.editing], true)
		check(tag + ".time", planner.editing.epoch_s, line.active().state.elapsed_s + delay)
	else:
		check(tag + ".proposal", planner.solution == proposal, true)
		check(tag + ".impulses", _commands(planner.proposed()), _commands(proposal.nodes))
		var use: Button = planner.ui.buttons.UsePair
		check(tag + ".consent", use.is_visible_in_tree() and not use.disabled
			and use.text == ("Use both burns" if proposal.nodes.size() == 2 else "Use 3 burns"), true)
	check(tag + ".kept", atlas.solution == proposal, true)
	_passive(tag)
	if keys:
		await press(KEY_ESCAPE)
	else:
		await _desk("Return")
	check(tag + ".back", deck.chart.is_visible_in_tree() and not planner.visible, true)
	await click("Range/Chart/System")
	check(tag + ".restored", atlas.is_visible_in_tree() and atlas.solution == proposal
		and atlas.pinned and atlas.cursor_s == delay, true)
	_passive(tag + ".cancel")


func _journey() -> void:
	flight = line.snapshot().duplicate(true)
	schedule = line.burns().snapshot().duplicate(true)
	check("parking", "%.2f" % (line.active().state.altitude_m / 1000.0), "150.00")
	check("unscheduled", schedule.nodes.is_empty(), true)
	review = app.get_node(PANEL + "Review")
	plan = app.get_node(PANEL + "Plan")
	await click(PANEL + "Transfer")
	_empty("start")
	await click(PANEL + "Find")
	_offer("moon", "skein", 2)
	if atlas.solution.is_empty():
		return
	await inspect("review_skein")
	await _visit("pointer", false, false)
	if not await _target_orra():
		return
	await click(PANEL + "Compare")
	var routes = atlas.get_node_or_null("Routes")
	check("grid", routes and routes.is_visible_in_tree(), true)
	if not routes:
		return
	while routes.working():
		await process_frame
	await click(ROUTES + "Grid/Cell31")
	if routes.get_node("Direction").text != "Prograde":
		await click(ROUTES + "Alternate")
	check("prograde", routes.get_node("Direction").text, "Prograde")
	await click(ROUTES + "Preview")
	check("frames", atlas.proposed.burns.map(func(b): return b.primary), ["vela", "star", "orra"])
	if atlas.solution.is_empty():
		return
	_offer("planet", "orra", 3)
	await inspect("review_orra")
	await _interrupt()
	await click(PANEL + "Orbit")
	check("elsewhere", not review.is_visible_in_tree() and _face(plan, UI.PRIMARY, UI.DARK), true)
	await click(PANEL + "Transfer")
	check("resumed", not review.disabled and _face(review, UI.PRIMARY, UI.DARK), true)
	await _visit("keyboard", false, true)
	await _visit("button", true, false)
	# Move the pin away from capture. A new burn must follow the pin
	# while the untouched three-burn route stays available on return.
	await text_in(PANEL + "Time", "123")
	await press(KEY_ENTER)
	check("moved", atlas.pinned and atlas.cursor_s == 123.0 and atlas.solution.nodes.size() == 3, true)
	await _visit("shortcut", true, true)
	await text_in(PANEL + "Earliest", "1")
	await press(KEY_ENTER)
	_empty("cleared")
	_passive("finish")


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://transfer-review.json"
	root.add_child(app)
	await process_frame
	await _lift()
	if await _chart("entry"):
		await _journey()
	print("DONE ", count)
	quit(1 if failed else 0)

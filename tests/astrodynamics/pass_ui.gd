extends "res://tests/astrodynamics/orbital_atlas.gd"
## Use the public chart controls. A report remains a read-only observation
## until the navigator explicitly elects to pin an instant on the atlas.
var view
const HOME := {"system_id":"vela", "version":1, "body_id":"vela"}


func _run() -> void:
	var actor := vehicle(1750000.0, 0.0)
	var other := vehicle(1750000.0, PI)
	var queue := Queue.new()
	atlas = Atlas.new()
	atlas.position = Vector2(0, 76)
	root.add_child(atlas)
	atlas.plan_requested.connect(func(_epoch, _peer): receipts.append("plan"))
	atlas.advance.connect(func(_delta): receipts.append("advance"))
	atlas.back.connect(func(): receipts.append("back"))
	atlas.play_requested.connect(func(on): receipts.append("play" if on else "pause"))
	var original := [actor.snapshot(), other.snapshot(), queue.snapshot()]
	atlas.present(actor, [actor,other], 120.0, queue, false)
	await process_frame
	await click("Target")
	check("pass.entry", atlas.has_node("Console/Passes"), true)
	if not failed:
		_picker_cases(actor, other, queue)
		await _run_view(actor, other, queue)
		check("pass.detached", [actor.snapshot(), other.snapshot(), queue.snapshot()] == original, true)
		if not failed:
			await _ticks(actor, other, queue)
	atlas.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)


func _picker_cases(actor, other, queue) -> void:
	var picker: OptionButton = atlas.get_node("Console/Destination")
	var order := []
	check("pass.home", atlas.destinations.home_id, "vela")
	check("pass.root", atlas.destinations.root_id, "star")
	check("pass.boundary", atlas.atmosphere_m("vela"), Atlas.System.Orbit.boundary(Atlas.System.environment("vela")))
	check("pass.none", atlas.atmosphere_m("skein"), 0.0)
	for i in picker.item_count:
		order.append(picker.get_item_metadata(i))
	check("pass.menu", order, ["vela", "skein", "orra", "star", 0])
	check("pass.default", atlas.target_id, "skein")
	# A body id can begin with 'peer-' in an independently authored
	# system. Only an integer in the menu denotes a vessel.
	atlas.choose_target("peer-0")
	check("pass.typed", atlas.target_peer() == null and atlas.target_id == "skein", true)
	atlas.choose_target("peer-alias")
	check("pass.no_parse", atlas.target_peer() == null, true)
	atlas.choose_target(0)
	check("pass.match", atlas.target_peer() == other, true)
	check("pass.no_peer_route", atlas.get_node("Console/Find").disabled, true)
	atlas.choose_target(-1)
	atlas.choose_target(4)
	check("pass.keep", atlas.target_peer() == other, true)
	var newcomer := vehicle(1830000.0, 0.1)
	atlas.present(actor, [newcomer,other], 120.0, queue, false)
	check("pass.reorder", atlas.target_peer() == other and picker.selected == 5, true)
	atlas.present(actor, [newcomer], 120.0, queue, false)
	check("pass.removal", atlas.target_peer() == null and picker.selected == 0, true)
	atlas.present(actor, [actor,other], 120.0, queue, false)
	atlas.choose_target("skein")
	check("pass.return", atlas.target_peer() == null and picker.selected == 1, true)


func _at(path: String) -> void:
	var control = view.get_node(path)
	if not control.is_visible_in_tree() or (control is Button and control.disabled):
		check("pass.disabled." + path, false, true)
		return
	var point: Vector2 = control.get_global_rect().get_center()
	button(point, MOUSE_BUTTON_LEFT, true)
	button(point, MOUSE_BUTTON_LEFT, false)
	await process_frame


func _edit(path: String, value: String) -> void:
	await _at(path)
	var field: LineEdit = view.get_node(path)
	field.select_all()
	for letter in value:
		var event := InputEventKey.new()
		event.keycode = letter.unicode_at(0)
		event.unicode = event.keycode
		event.pressed = true
		root.push_input(event, true)
		event.pressed = false
		root.push_input(event, true)
	await process_frame


func _settle() -> void:
	while view.working():
		await process_frame
	await process_frame


func _run_view(actor, other, queue) -> void:
	var period: float = actor.state.period_s
	var ids := {actor:23,other:74}
	var keys := {actor:HOME.duplicate(), other:HOME.duplicate()}
	atlas.present(actor, [actor,other], 120.0, queue, false, ids, keys)
	atlas.choose_target(0)
	await type_number("Span", str(ceili(3.12 * period)))
	await click("Passes")
	view = atlas.get_node_or_null("Passes")
	check("pass.open", view != null and view.visible, true)
	if failed:
		return
	check("pass.exclusive", not atlas.plot.visible and not atlas.console.visible, true)
	await _settle()
	check("pass.report", view.result.get("ok", false), true)
	if failed:
		print(view.get_node("Notice").text)
		return
	check("pass.label", view.get_node("Title").text.contains("74") and view.get_node("Title").text.contains("23"), true)
	check("pass.peer", view.result.target_kind, "vessel")
	var turns: Array = view.result.events.filter(func(row): return row.verified_pass)
	check("pass.each_lap", turns.size(), 6)
	check("pass.maxima", view.result.events.filter(func(row): return row.tag == "peak").size(), 6)
	if failed:
		return
	for i in turns.size():
		check("pass.turn." + str(i), turns[i].time_s, (i+1) * period / 2.0, 1.0e-5)
		check("pass.distance." + str(i), turns[i].distance_m, 0.0, 1.0e-4)
	var selected: float = view.selection.time_s
	check("pass.closest", selected, 0.0)
	await _at("Next")
	check("pass.next", view.selection.time_s > period, true)
	await _at("Previous")
	await _at("Row2")
	check("pass.row", view.selection.time_s, turns[0].time_s)
	press(KEY_RIGHT)
	check("pass.right", view.selection.tag, "peak")
	press(KEY_LEFT)
	check("pass.left", view.selection.time_s, turns[0].time_s)
	var chart = view.get_node("Plot")
	var point: Vector2 = chart.global_position + chart.project(turns[4])
	move(point)
	button(point, MOUSE_BUTTON_LEFT, true)
	button(point, MOUSE_BUTTON_LEFT, false)
	await process_frame
	check("pass.focus_marker", view.selection.time_s, turns[4].time_s)
	check("pass.coincidence", view.get_node("Range").text.contains("≈"), true)
	check("pass.axis", view.get_node("Reading").text.ends_with("Vela frame"), true)
	check("pass.no_radius", view.get_node_or_null("Altitude") != null and view.get_node("Altitude").text.is_empty(), true)
	check("pass.noise", view.get_node("Coverage").text.contains("nm"), true)
	await capture("passes")
	await _at("Zoom")
	await _settle()
	check("pass.zoom", view.result.first_s > 0.0 and view.result.last_s < atlas.span_s, true)
	check("pass.focused", view.result.first_s < turns[4].time_s and view.result.last_s > turns[4].time_s, true)
	var exact := [view.result.first_s, view.result.last_s]
	var first_label: String = view.get_node("First").text
	check("pass.short_bounds", first_label.length() <= 14 and view.get_node("Last").text.length() <= 14, true)
	await _at("Scan")
	await _settle()
	check("pass.repeat_zoom", [view.result.first_s,view.result.last_s], exact)
	await _edit("First", first_label)
	await _at("Scan")
	await _settle()
	check("pass.retype_bound", view.result.first_s, first_label.to_float())
	check("pass.keep_untouched", view.result.last_s, exact[1])
	await _edit("First", "45")
	check("pass.withdrawn", view.result.is_empty() and view.get_node("Pin").disabled, true)
	await _edit("Last", "32")
	await _at("Scan")
	check("pass.inverted", not view.working() and view.get_node("Pin").disabled, true)
	await _edit("First", "12.5")
	await _edit("Seconds", "0")
	await _at("Scan")
	check("pass.precision", not view.working() and view.get_node("Pin").disabled, true)
	await _edit("Seconds", "0.001")
	await _edit("Metres", "0.02")
	await _at("Scan")
	await _settle()
	check("pass.first", view.result.first_s, 12.5)
	check("pass.last", view.result.last_s, 32.0)
	check("pass.edge", view.selection.tag, "endpoint")
	check("pass.not_turn", view.selection.verified_pass, false)
	await _at("Reset")
	await _settle()
	check("pass.restore", view.result.last_s, atlas.span_s)
	await _at("Row2")
	var pin_s: float = view.selection.time_s
	await _at("Pin")
	check("pass.pin_close", not view.visible and atlas.plot.visible and atlas.console.visible, true)
	check("pass.pin", atlas.pinned and atlas.cursor_s == pin_s, true)
	check("pass.no_commands", receipts, [])
	atlas.choose_target("vela")
	await click("Passes")
	await _settle()
	check("pass.body", view.result.target_kind, "body")
	check("pass.stationary", view.result.stationary.is_empty(), false)
	check("pass.circular", view.result.events.any(func(row): return row.verified_pass), false)
	check("pass.circular_unit", view.get_node("Range").text, "1750.0 km")
	if view.has_node("Altitude"):
		check("pass.radius", view.get_node("Altitude").text, "Altitude   150.0 km")
		check("pass.sphere", view.get_node("Altitude").tooltip_text.contains("reference radius"), true)
		await _edit("Last", "6")
		check("pass.withdraw_altitude", view.get_node("Altitude").text.is_empty(), true)
		await _at("Reset")
		await _settle()
	else:
		check("pass.height_missing", false, true)
	await capture("stationary")
	press(KEY_ESCAPE)
	check("pass.escape", not view.visible and atlas.cursor_s == pin_s, true)
	await click("Passes")
	press(KEY_M)
	check("pass.map", not view.visible and receipts.is_empty(), true)
	await click("Passes")
	# The environment did not change. Only the authoritative identity did.
	keys[actor] = {}
	atlas.present(actor, [actor,other], 120.0, queue, false, ids, keys)
	check("pass.withdraw_frame", not view.visible and atlas.coast.initial_key().is_empty(), true)
	check("pass.local", atlas.primary, "local")
	check("pass.no_key", atlas.get_node("Console/Passes").disabled, true)
	check("pass.no_guess", atlas.get_node("Console/Find").disabled, true)
	check("pass.no_closest", atlas.get_node("Console/Nearest").disabled, true)
	# Withdraw old data on an inconsistent edition, even on an already
	# selected craft with exactly the same environment and tick.
	keys[actor] = {"system_id":"vela", "version":2, "body_id":"vela"}
	atlas.present(actor, [actor,other], 120.0, queue, false, ids, keys)
	check("pass.wrong_edition", atlas.primary, "local")
	check("pass.isolated_path", not atlas.coast.legs.is_empty(), true)
	check("pass.diagnostic", not atlas.warning.is_empty(), true)
	keys[actor] = HOME.duplicate()
	atlas.present(actor, [actor,other], 120.0, queue, false, ids, keys)
	keys[other] = {}
	atlas.present(actor, [actor,other], 120.0, queue, false, ids, keys)
	atlas.choose_target(0)
	check("pass.unknown_peer", atlas.get_node("Console/Passes").disabled, true)
	check("pass.unknown_pin", atlas.nearest.is_empty(), true)
	keys[other] = HOME.duplicate()
	atlas.present(actor, [actor,other], 120.0, queue, false, ids, keys)
	atlas.choose_target(0)
	check("pass.key_restored", atlas.get_node("Console/Passes").disabled, false)
	for i in 8:
		atlas.open_passes()
		atlas.hide()
		atlas.show()
	check("pass.hidden", not view.visible and not view.working(), true)
	await process_frame
	check("pass.stop", receipts, [])


func _ticks(actor, other, queue) -> void:
	# Two clock samples round to the same binary64 second. A zero offset
	# would invent an exact simultaneous encounter at the left endpoint.
	check("pass.advance", actor.advance(0.003125), true)
	var now := 1.0e15
	var old: Dictionary = actor.snapshot()
	atlas.present(actor, [actor,other], now, queue, false, {actor:21,other:24}, {actor:HOME,other:HOME})
	atlas.choose_target(0)
	atlas.duration(8.0)
	await click("Passes")
	await _settle()
	check("pass.signed_delay", view.result.first_s, 0.003125, 1.0e-12)
	# The target tab, quick nearest button and expanded chart agree.
	var first: float = view.result.first_s
	check("pass.quick_lag", atlas.nearest.time_s, first, 1.0e-12)
	var observation := Atlas.Relative.read(atlas.coast, atlas.target(), first)
	check("pass.quick_edge", Atlas.Relative.read(atlas.coast, atlas.target(), 0.0).is_empty(), true)
	check("pass.quick_distance", observation.distance_m, view.result.points.front().distance_m, 1.0e-7)
	check("pass.lag_m", view.result.points.front().distance_m, sqrt(2.4e13/1750000.0)*0.003125, 1.0e-6)
	check("pass.clock_unchanged", actor.snapshot() == old, true)
	check("pass.shared_tick", view.result.clipped, true)
	await _at("Pin")
	check("pass.pin_small", atlas.cursor_s, first)
	check("pass.elapsed_pin", atlas.get_node("Console/Advance").disabled, true)
	atlas.inspect(1.0, true)
	var waits := []
	atlas.advance.connect(func(dt): waits.append(dt))
	atlas.jump()
	check("pass.wait", waits[0] if waits else -1, 1.0 - first, 1.0e-12)
	atlas.present(other, [actor,other], now, queue, false, {actor:21,other:24}, {actor:HOME,other:HOME})
	check("pass.changed", not view.visible, true)
	atlas.choose_target(0)
	atlas.duration(8.0)
	await click("Passes")
	await _settle()
	check("pass.reciprocal_far", Atlas.Relative.read(atlas.coast, atlas.target(), 8.0).is_empty(), true)
	check("pass.reciprocal_delay", view.result.last_s, 8.0 - 0.003125, 1.0e-12)
	check("pass.reciprocal_m", view.result.points.front().distance_m, sqrt(2.4e13/1750000.0)*0.003125, 1.0e-6)
	atlas.open_passes()

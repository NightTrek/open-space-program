extends "res://tests/astrodynamics/orbital_atlas.gd"
## Verify the host, including replacing or hiding a forecast under an
## active comparison. The instrument has no control authority.
const HOME := {"system_id": "vela", "version": 1, "body_id": "vela"}
var panel


func _run() -> void:
	var actor := vehicle(1750000.0, 0.0)
	var other := vehicle(2070000.0, deg_to_rad(13.0))
	var queue := Queue.new()
	atlas = Atlas.new()
	atlas.position = Vector2(0, 76)
	root.add_child(atlas)
	atlas.plan_requested.connect(func(_t, _peer): receipts.append("plan"))
	atlas.advance.connect(func(_delta): receipts.append("advance"))
	atlas.back.connect(func(): receipts.append("back"))
	atlas.play_requested.connect(func(on): receipts.append("play" if on else "pause"))
	var initial := [actor.snapshot(), other.snapshot(), queue.snapshot()]
	atlas.present(actor, [other], 120.0, queue, false, {actor: 23, other: 74}, {actor: HOME, other: HOME})
	await process_frame
	check("gravity.entry", atlas.has_node("Console/Gravity"), true)
	if not failed:
		await _exercise(actor, other, queue)
		check("gravity.no_edits", [actor.snapshot(), other.snapshot(), queue.snapshot()] == initial, true)
	atlas.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)


func _settle() -> void:
	while atlas.working():
		await process_frame
	await process_frame


func _exercise(actor, other, queue) -> void:
	var opener: Button = atlas.get_node("Console/Gravity")
	check("gravity.eligible", opener.is_visible_in_tree() and not opener.disabled, true)
	check("gravity.heading", not opener.get_rect().intersects(atlas.get_node("Console/Back").get_rect()), true)
	atlas.inspect(75.0, true)
	var before := [atlas.target_id, atlas.span_s, atlas.cursor_s, atlas.pinned]
	await click("Gravity")
	panel = atlas.get_node_or_null("Gravity")
	check("gravity.open", panel != null and panel.is_visible_in_tree(), true)
	if failed:
		return
	check("gravity.hide", not atlas.plot.visible and not atlas.console.visible, true)
	await _settle()
	var report: Dictionary = panel.result
	check("gravity.result", report.get("ok", false), true)
	if failed:
		print(panel.get_node("Notice").text)
		return
	check("gravity.ship", panel.get_node("Route").text.contains("#23"), true)
	check("gravity.key", report.initial_key, HOME)
	check("gravity.moon", report.closest.body_key.body_id, "skein")
	check("gravity.coast", report.start_s, 0.0)
	check("gravity.inputs", report.perturber_keys, [atlas.frames.key("skein")])
	check("gravity.independent", report.points.back().separation_m > 0.0, true)
	var notice: String = panel.get_node("Notice").text
	check("gravity.source_names", notice, "This coast excludes gravity from Star and Orra.")
	await capture("gravity_coast")
	press(KEY_ESCAPE)
	check("gravity.local_back", not panel.visible and atlas.plot.visible and atlas.console.visible, true)
	check("gravity.unmodified", [atlas.target_id, atlas.span_s, atlas.cursor_s, atlas.pinned], before)
	check("gravity.restored_focus", opener.has_focus(), true)
	check("gravity.no_command", receipts.is_empty(), true)
	atlas.choose_target(0)
	check("gravity.peer", opener.disabled, true)
	atlas.open_gravity()
	check("gravity.no_peer", not panel.visible, true)
	atlas.choose_target("vela")
	await click("Gravity")
	await _settle()
	check("gravity.home", panel.result.get("ok", false), true)
	if failed:
		return
	check("gravity.no_double_gravity", panel.result.perturber_keys.is_empty(), true)
	check("gravity.kepler", panel.result.points.back().separation_m, 0.0)
	press(KEY_M)
	check("gravity.map", not panel.visible and receipts.is_empty(), true)
	atlas.choose_target("skein")
	atlas.open_gravity()
	atlas.duration(600.0)
	check("gravity.span", not panel.visible and not atlas.working(), true)
	atlas.open_gravity()
	atlas.choose_target("orra")
	check("gravity.target", not panel.visible and not atlas.working(), true)
	atlas.open_gravity()
	atlas.present(other, [actor], 120.0, queue, false, {actor: 23, other: 74}, {actor: HOME, other: HOME})
	check("gravity.ship_changed", not panel.visible and not atlas.working(), true)
	var wrong := HOME.duplicate()
	wrong.version = 2
	atlas.present(actor, [other], 120.0, queue, false, {}, {actor: wrong, other: HOME})
	check("gravity.foreign", opener.disabled, true)
	atlas.present(actor, [other], 120.0, queue, true, {}, {actor: HOME, other: HOME})
	atlas.open_gravity()
	check("gravity.pause", receipts, ["pause"])
	atlas.hide()
	check("gravity.hidden", not panel.visible and not atlas.working(), true)
	atlas.show()
	atlas.present(actor, [other], 120.0, queue, false, {}, {actor: HOME, other: HOME})
	for i in 12:
		atlas.open_gravity()
		atlas.hide()
		atlas.show()
	await process_frame
	check("gravity.closed", not panel.visible and not atlas.working(), true)
	check("gravity.read_only", receipts, ["pause"])
	atlas.open_gravity()

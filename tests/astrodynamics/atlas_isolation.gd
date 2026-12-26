extends "res://tests/astrodynamics/orbital_atlas.gd"
## An unbound flight and a rejected edition can share a display label
## and even physical constants without sharing an inertial origin.
const Reference = preload("res://core/astrodynamics/reference.gd")
const HOME := Atlas.Forecast.Origins.HOME
const EPOCH_S := 10782000.0


func _run() -> void:
	var actor := vehicle(1750000.0, deg_to_rad(13.0))
	var other := vehicle(1780000.0, 0.0)
	var third := vehicle(1810000.0, deg_to_rad(3.0))
	for craft in [actor, other, third]:
		craft.reference = Reference.new(EPOCH_S)
	var before := [actor.snapshot(), other.snapshot(), third.snapshot()]
	var foreign := HOME.duplicate()
	foreign.version += 1
	var keys := {actor: foreign, other: {}, third: HOME.duplicate()}
	var ids := {actor: 3, other: 7, third: 9}
	atlas = Atlas.new()
	atlas.position = Vector2(0, 76)
	root.add_child(atlas)
	atlas.present(actor, [other, third], EPOCH_S, null, false, ids, keys)
	check("isolate.warning", not atlas.warning.is_empty(), true)
	check("isolate.label", atlas.primary, "local")
	check("isolate.title", atlas.frame_label(), "Flight 03   /   isolated")
	await click("Target")
	_pick(0)
	await process_frame
	check("isolate.subject", atlas.target_peer() == other, true)
	check("isolate.no_scan", atlas.can_scan(), false)
	check("isolate.no_nodes", atlas.nodes.is_empty(), true)
	check("isolate.no_approach", atlas.nearest.is_empty(), true)
	check("isolate.own", _traces(), ["coast"])
	check("isolate.no_pick", _picks(), [])
	check("isolate.no_tilt", atlas.get_node("Console/AN").disabled and atlas.get_node("Console/DN").disabled, true)
	await capture("isolated_home")
	var queue := Queue.new()
	var burn := {"epoch_s": 180.0, "forward_mps": 12.0, "outward_mps": 0.0, "normal_mps": 0.0}
	check("isolate.draft", queue.command(actor, "add", burn), true)
	var plan := queue.snapshot()
	atlas.present(actor, [other, third], EPOCH_S, queue, false, ids, keys)
	check("isolate.own_burn", atlas.marks.any(func(m): return m.kind == "BURN"), true)
	check("isolate.plan", _traces().has("plan"), true)
	await click("System")
	check("isolate.system", atlas.focus_id, "star")
	check("isolate.comparable", _traces(), ["flight-9"])
	check("isolate.available", atlas.plot.bodies.size(), atlas.destinations.ids().size())
	check("isolate.no_markers", atlas.marks, [])
	check("isolate.events", atlas.get_node("Console/Events").item_count, 1)
	await click("Focus")
	check("isolate.focus", atlas.focus_id, "local")
	check("isolate.guest_title", atlas.frame_label(), "Flight 07   /   isolated")
	check("isolate.single", _traces(), ["flight-7"])
	check("isolate.pick", _picks(), [7])
	check("isolate.no_overlay", atlas.marks.is_empty(), true)
	check("isolate.focus_actor", atlas.ship == actor, true)
	await capture("isolated_guest")
	check("isolate.queue", queue.snapshot() == plan, true)
	atlas.present(actor, [third, other], EPOCH_S, null, false, ids, keys)
	await process_frame
	check("isolate.keep", atlas.target_peer() == other, true)
	check("isolate.reorder_title", atlas.frame_label(), "Flight 07   /   isolated")
	check("isolate.reorder", _traces(), ["flight-7"])
	atlas.present(actor, [third], EPOCH_S, null, false, ids, keys)
	await process_frame
	check("isolate.retired", atlas.target_peer() == null, true)
	check("isolate.suggestion", atlas.destinations.has(atlas.target_id), true)
	check("isolate.return", _traces(), ["coast"])
	check("isolate.local", atlas.frame_mode, "local")
	keys[actor] = HOME.duplicate()
	atlas.present(actor, [other], EPOCH_S, null, false, ids, keys)
	_pick(0)
	await click("Focus")
	check("isolate.guest", _traces(), ["flight-7"])
	keys[other] = HOME.duplicate()
	atlas.present(actor, [other], EPOCH_S, null, false, ids, keys)
	await process_frame
	check("isolate.restored", atlas.focus_id, "vela")
	check("isolate.restored_title", atlas.frame_label(), "Vela   /   inertial")
	check("isolate.pair", _traces(), ["flight-7", "coast"])
	check("isolate.usable", atlas.can_scan(), true)
	check("isolate.inclined", atlas.nodes.get("inclination_deg"), 13.0, 1e-8)
	await click("System")
	var valid_nodes: Array = atlas.marks.filter(func(m): return m.kind in ["AN", "DN"])
	check("isolate.nodes", valid_nodes.size(), 2)
	check("isolate.positions", valid_nodes.all(func(m): return m.has_all(["time_s", "position_m"])), true)
	check("isolate.preserved", before == [actor.snapshot(), other.snapshot(), third.snapshot()], true)
	atlas.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)


func _pick(index: int) -> void:
	var picker: OptionButton = atlas.get_node("Console/Destination")
	for i in picker.item_count:
		var value: Variant = picker.get_item_metadata(i)
		if value is int and value == index:
			picker.select(i)
			picker.item_selected.emit(i)
			return


func _traces() -> Array:
	var result := []
	for path in atlas.rows:
		if path.points:
			result.append("flight-%d" % atlas.flight_number(path.index) if path.role == "peer" else path.role)
	return result


func _picks() -> Array:
	var result := []
	for hit in atlas.plot._ink._hits:
		if hit.key is int:
			var id: int = atlas.flight_number(hit.key)
			if id not in result:
				result.append(id)
	return result

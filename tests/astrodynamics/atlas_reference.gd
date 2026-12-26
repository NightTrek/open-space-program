extends "res://tests/astrodynamics/orbital_atlas.gd"
## Follow the same solved position through a moving target frame and a
## planetary transfer. The fractional tick is pending solver time.
const Reference = preload("res://core/astrodynamics/reference.gd")
const System = Reference.System
const Sunlight = preload("res://core/astrodynamics/sunlight.gd")
const LAUNCH_S := 10782000.0


func _run() -> void:
	var actor := vehicle(1750000.0, 0.0)
	actor.reference = Reference.new(LAUNCH_S)
	var queue := Queue.new()
	atlas = Atlas.new()
	atlas.position = Vector2(0, 76)
	root.add_child(atlas)
	var keys := {actor: Atlas.Forecast.Origins.HOME}
	atlas.present(actor, [], LAUNCH_S, queue, false, {}, keys)
	check("reference.launch", atlas.coast.world_s, LAUNCH_S)
	check("reference.advance", actor.advance(1.0 + 0.875 / actor.state.hz), true)
	var clock: float = LAUNCH_S + actor.state.elapsed_s
	atlas.present(actor, [], clock, queue, false, {}, keys)
	var before := [actor.snapshot(), queue.snapshot()]
	await process_frame
	await click("Focus")
	check("reference.target", atlas.focus_id, "skein")
	check("reference.partial", actor.state.partial_tick, 0.875, 1e-12)
	check("reference.solved", atlas.coast.world_s, actor.solved_epoch_s(), 1e-8)
	check("reference.history", atlas.trail.size(), 2)
	_history("moon")
	await click("System")
	_history("star")
	_zoom()
	await _transfer()
	check("reference.immutable", before == [actor.snapshot(), queue.snapshot()], true)
	atlas.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)


func _history(tag: String) -> void:
	var end: Dictionary = atlas.trail.back()
	var marker: Dictionary = atlas.coast.at(0.0, atlas.focus_id)
	var point := System.convert(end.position_m, F.ZERO, atlas.primary, atlas.focus_id, end.epoch_s)
	check("reference.%s.time" % tag, end.epoch_s, marker.epoch_s)
	check("reference.%s.metres" % tag, F.norm(F.add(point.position_m, marker.position_m, -1.0)), 0.0, 1e-7)


func _zoom() -> void:
	# Keep the marker under the cursor while zooming to a metre per
	# pixel. History must join the marker even on a translated plot.
	var plot: Atlas.Plot = atlas.plot
	plot.orient("Plane")
	var ship: Array = atlas.coast.at(0.0, atlas.focus_id).position_m
	var last: Dictionary = atlas.trail.back()
	var trail := System.convert(last.position_m, F.ZERO, atlas.primary, atlas.focus_id, last.epoch_s)
	var step := pow(1.0 / plot.scale_px, 0.25)
	for i in 4:
		plot.zoom_at(plot.project(ship), step)
	var marker := plot.project(ship)
	check("reference.onscreen", Rect2(Vector2.ZERO, plot.size).has_point(marker), true)
	check("reference.pixels", plot.project(trail.position_m).distance_to(marker), 0.0, 0.01)
	atlas.focus("system")


func _transfer() -> void:
	var picker: OptionButton = atlas.get_node("Console/Destination")
	for i in picker.item_count:
		if picker.get_item_metadata(i) == "orra":
			picker.select(i)
			picker.item_selected.emit(i)
			break
	check("reference.selected", atlas.target_id, "orra")
	await click("Transfer")
	await click("Find")
	check("reference.solution", atlas.solution.get("ok"), true)
	if not atlas.solution:
		print(atlas.warning)
		return
	var initial := _geometry("initial")
	var span: float = atlas.plot.scale_px
	var scene: Vector2 = atlas.plot.get_global_rect().get_center()
	drag(scene, Vector2(32, -40), MOUSE_BUTTON_LEFT)
	press(KEY_F)
	check("reference.key", atlas.focus_id, "star")
	check("reference.fit", atlas.plot.scale_px, span, 1e-15)
	check("reference.refit", _geometry("refit") == initial, true)
	await click("Fit")
	check("reference.button", atlas.focus_id, "star")
	await capture("reference")
	atlas.clear_offer()
	press(KEY_F)
	check("reference.dismissed", atlas.frame_mode, "local")
	check("reference.home", atlas.focus_id, atlas.primary)
	var here: Vector2 = atlas.plot.project(atlas.coast.at(0.0).position_m)
	check("reference.visible", Rect2(Vector2.ZERO, atlas.plot.size).has_point(here), true)


func _geometry(tag: String) -> Array:
	var prefix := "reference.%s." % tag
	var pin: Dictionary = atlas.prediction().at(atlas.cursor_s)
	var epoch: float = atlas.coast.world_s + atlas.cursor_s
	var star := Sunlight.observe(pin.primary, pin.position_m, epoch)
	var target: Dictionary = atlas.plot.bodies.filter(func(b): return b.id == "orra").front()
	check(prefix + "primary", pin.primary, "orra")
	check(prefix + "time", target.epoch_s, epoch)
	check(prefix + "frame", target.frame, "star")
	check(prefix + "site", F.norm(F.add(target.position_m, System.local("orra", epoch).position_m, -1.0)), 0.0, 1e-5)
	check(prefix + "sun", F.norm(F.add(target.ship_sun, star.direction, -1.0)), 0.0, 1e-13)
	check(prefix + "lit", F.norm(F.add(target.sun, Sunlight.observe("orra", F.ZERO, epoch).direction, -1.0)), 0.0, 1e-13)
	check(prefix + "inside", target.inside, true)
	return [atlas.cursor_s, atlas.pinned, target.at, target.sun, target.ship_sun, atlas.marks.duplicate(true)]

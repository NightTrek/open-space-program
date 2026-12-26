extends "res://tests/navigation/site_time.gd"
## Render one physical sample through the chart and three flight desks.
## Changing the observed launch must leave the surface fixed on screen.
const Chart = preload("res://client/projection/chart.gd")
const Survey = preload("res://client/descent/survey.gd")
const Review = preload("res://client/descent/review.gd")
const Compass = preload("res://client/relaunch/compass.gd")
const Desk = preload("res://client/maneuvers/desk.gd")
const Worlds = preload("res://client/worlds/surfaces.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var pair := _flights("screens")
	var first := pair[0]
	var next := pair[1]
	var untouched := first.snapshot()
	var to_fixed := F.basis(F.spin(F.IDENTITY, RATE, -WORLD_S))
	var light := to_fixed * Worlds.light("vela", WORLD_S)
	var chart := Chart.new()
	root.add_child(chart)
	await process_frame
	chart.present(first, [next])
	check("chart.total", chart.traces.size(), 2)
	check("chart.epoch", chart.coast.world_s, WORLD_S)
	check("chart.other", chart.traces[1].coast.world_s, WORLD_S)
	check("chart.inertial", chart.traces[0].screen[0], chart.traces[1].screen[0])
	var axes := Basis(F.vector(chart._x), F.vector(chart._y), F.vector(chart._z))
	check("chart.axes", chart._map.get_shader_parameter("to_fixed"), to_fixed * axes)
	check("chart.day", chart._map.get_shader_parameter("sun"), light)
	check("chart.choose", chart.cycle_camera(), "Ground track")
	check("chart.current", chart.traces[0].screen[0], chart.traces[1].screen[0])
	check("chart.end", chart.traces[0].screen[-1], chart.traces[1].screen[-1])
	var review := Review.new()
	review.capture(next)
	check("chart.before", review.current(next, {}), true)
	next.reference = Reference.new(WORLD_S + 1.0)
	chart.present(first, [next])
	check("chart.revised", chart.traces[1].coast.world_s, WORLD_S + 1.0)
	check("chart.invalidated", review.current(next, {}), false)
	next.reference = Reference.new(WORLD_S)
	chart.present(first)
	if DisplayServer.get_name() != "headless":
		var a := await _image()
		chart.present(next)
		var b := await _image()
		check("chart.identical", a.get_data() == b.get_data(), true)
		var colours := {}
		for x in a.get_width():
			var pixel := a.get_pixel(x, a.get_height() >> 1)
			if pixel.a > 0.0:
				colours[pixel.to_rgba32()] = true
		check("chart.drawn", colours.size() > 1, true)
		# A fixed background would also match after a vessel switch.
		# Turn the same world under the same inertial observation.
		next.reference = Reference.new(WORLD_S + AGE_S)
		chart.present(next)
		var changed := await _image()
		check("chart.turned", b.get_data() != changed.get_data(), true)
		next.reference = Reference.new(WORLD_S)
	chart.queue_free()
	await process_frame
	var survey := Survey.new()
	var compass := Compass.new()
	for display in [survey, compass]:
		display.size = Vector2(560, 440)
		root.add_child(display)
	survey.show_flight(Monitor.read(first, {}, 16), first, {})
	compass.present(Readings.sample(first, [first], {}, 120000.0, 90.0), first, true)
	check("chart.survey", survey._chart.get_shader_parameter("sun_vec"), light)
	check("chart.compass", compass._material.get_shader_parameter("sun_vec"), light)
	survey.queue_free()
	compass.queue_free()
	await process_frame
	var desk := Desk.new()
	root.add_child(desk)
	var queue := Desk.Queue.new()
	desk.present(first, queue, [], true)
	check("chart.maneuver", desk.plot.coast.world_s, WORLD_S)
	check("chart.local", desk.plot.coast.epoch_s, AGE_S)
	check("chart.fixed", desk.plot._ground.get_shader_parameter("to_fixed"), to_fixed)
	# Rebind the same vehicle at rest on the clock. Positions, burns
	# and elapsed time are unchanged, so the launch origin is the key.
	desk.present(first, queue)
	await process_frame
	await process_frame
	check("chart.paused", desk.plot.coast.world_s, WORLD_S)
	var original := first.reference
	first.reference = Reference.new(WORLD_S - AGE_S + 1.0)
	desk.present(first, queue)
	await process_frame
	await process_frame
	check("chart.new_desk", desk.plot.coast.world_s, WORLD_S + 1.0)
	first.reference = original
	check("chart.immutable", first.snapshot() == untouched, true)
	desk.queue_free()
	await process_frame
	print("DONE ", checks)
	quit(1 if failures else 0)


func _image() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().get_region(Rect2i(Chart.PLOT))

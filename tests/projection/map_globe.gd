extends "res://tests/projection_ui.gd"
## Inspect the real local chart in its normal and enlarged presentation.
## Only the plot and its material are enlarged. All input remains on Chart.
const WIDE := 1280.0 / 736.0
const ALTITUDE := 150000.0
const System = preload("res://core/astrodynamics/system.gd")


func _frame(tag: String) -> Image:
	await process_frame
	if DisplayServer.get_name() == "headless":
		return null
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("globe.png." + tag, frame.save_png("res://reports/map_globe_" + tag + ".png"), OK)
	return frame


func _wide() -> void:
	chart.size = root.content_scale_size
	chart._legend.hide()
	var shift := Vector2(0, 56) - Chart.PLOT.position * WIDE
	chart._world.position = shift
	chart._world.scale = Vector2.ONE * WIDE
	chart._plot.pivot_offset = (Chart.PLOT.position - Vector2(0, 56)) / (WIDE - 1.0)
	chart._plot.scale = Vector2.ONE * WIDE


func _centre() -> Vector2:
	return chart._world.get_global_transform() * chart._map.get_shader_parameter("disk")


func _radius() -> float:
	return chart._map.get_shader_parameter("pixels") * WIDE


func _sample(image: Image, p: Vector2) -> Color:
	return image.get_pixelv(Vector2i(p.floor()))


# The old field repeated on a 1,130 km square. At this orbit, two patches
# 164 px apart shared the same islands on both axes. Compare only pairs in
# the interior so the atmospheric rim and route cannot mask the repetition.
func _correlation(image: Image, centre: Vector2, radius: float, delta: Vector2) -> float:
	var samples: Array[Vector2] = []
	var extent := ceili(radius * 0.60)
	for y in range(-extent, extent, 2):
		for x in range(-extent, extent, 2):
			var p := Vector2(x, y)
			if maxf(p.length(), (p + delta).length()) <= radius * 0.60:
				samples.append(Vector2(_sample(image, centre + p).g, _sample(image, centre + p + delta).g))
	return _pearson(samples)


func _pearson(samples: Array[Vector2]) -> float:
	var count := float(samples.size())
	var a := 0.0
	var b := 0.0
	var aa := 0.0
	var bb := 0.0
	var ab := 0.0
	for pair in samples:
		a += pair.x
		b += pair.y
		aa += pair.x * pair.x
		bb += pair.y * pair.y
		ab += pair.x * pair.y
	var spread := (count * aa - a * a) * (count * bb - b * b)
	return (count * ab - a * b) / sqrt(spread) if spread > 0.0 else NAN


func _surface(image: Image, centre: Vector2, radius: float) -> void:
	check("globe.native", image.get_size(), Vector2i(1280, 800))
	var step := roundf(radius * 1130000.0 / R)
	for axis in [Vector2.RIGHT, Vector2.DOWN]:
		var peak := _correlation(image, centre, radius, axis * step)
		var side := _correlation(image, centre, radius, axis * (step - 12.0))
		side += _correlation(image, centre, radius, axis * (step + 12.0))
		print("MAP lag ", axis, " ", peak, " excess ", peak - side * 0.5)
		check("globe.repeat." + ("x" if axis.x else "y"), peak - side * 0.5 < 0.25, true)
	# Camera right is -Z and up is +Y. Sample opposite arcs about Vela's
	# inspection light, clear of the vehicle and its trajectory.
	var sun := Vector2(-0.42, -0.59).normalized()
	var day := 0.0
	var night := 0.0
	var clipped := 0
	for i in range(-40, 41):
		var offset := sun.rotated(deg_to_rad(i)) * radius
		var lit := _sample(image, centre + offset)
		var dark := _sample(image, centre - offset)
		day += lit.get_luminance()
		night += dark.get_luminance()
		clipped += int(lit.b > 0.99) + int(dark.b > 0.99)
	print("MAP rim ", day / 81.0, " ", night / 81.0, " clipped ", clipped)
	check("globe.lit", (day - night) / 81.0 > 0.08, true)
	check("globe.glare", clipped < 40, true)


# Compare land and water at the same body-fixed coordinates. Green minus
# blue is less sensitive to clouds and highlights than absolute brightness.
func _relief(image: Image, p: Vector2) -> float:
	var color := _sample(image, p)
	return color.g - color.b


func _landmarks(globe: Image, tilt: Image, track: Image, camera: Basis, centre: Vector2, radius: float) -> void:
	var flat: Array[Vector2] = []
	var turned: Array[Vector2] = []
	var origin := _centre()
	var scale := _radius()
	for lat in range(-77, -27, 3):
		for lon in range(-173, 175, 6):
			var u := deg_to_rad(lon)
			var v := deg_to_rad(lat)
			var n := Vector3(-sin(v), cos(v) * cos(u), -cos(v) * sin(u))
			var value := _relief(globe, centre + Vector2(-n.z, -n.y) * radius)
			flat.append(Vector2(value, _relief(track, origin + Vector2(u, -v) * scale)))
			var eye := camera.transposed() * n
			if eye.z > 0.5:
				turned.append(Vector2(value, _relief(tilt, centre + Vector2(eye.x, -eye.y) * radius)))
	check("globe.landmarks", _pearson(flat) > 0.68, true)
	check("globe.rotation", turned.size() > 250 and _pearson(turned) > 0.68, true)


func _seam(frame: Image) -> void:
	var centre := _centre()
	var px := _radius() # pixels per radian in ground track
	var delta := 0.0
	var count := 0
	for lat in range(-78, 79):
		if absi(lat) < 10:
			continue
		var p := centre - Vector2(0.0, deg_to_rad(lat) * px)
		var edge := Vector2(PI * px - 3.0, 0)
		delta += absf(_sample(frame, p - edge).get_luminance() - _sample(frame, p + edge).get_luminance())
		count += 1
	check("globe.wrap", delta / count < 0.09, true)


func _airless() -> void:
	var env := System.environment("skein")
	var r: float = env.radius_m + ALTITUDE
	var ship := Craft.new()
	var design := {"name":"Myra", "bay":"vertical", "parts":[
		{"id":1, "part_id":"pod", "parent":0, "transform":Transform3D.IDENTITY}]}
	check("globe.configure", ship.configure(design, {"position_m":[0,r,0], "velocity_mps":[0,0,-sqrt(env.mu/r)],
		"environment":env}), true)
	var before := ship.snapshot()
	chart.present(ship)
	check("globe.skein", [chart.primary_name, chart._map.get_shader_parameter("world"),
		chart._map.get_shader_parameter("atmosphere")], ["Skein", 1, false])
	var image := await _frame("skein")
	if image:
		var luminous := 0
		for i in 360:
			var p := _centre() + Vector2.RIGHT.rotated(deg_to_rad(i)) * (_radius() + 2.0)
			luminous += int(_sample(image, p).b > 0.48)
		check("globe.vacuum", luminous < 30, true)
	check("globe.unchanged", ship.snapshot() == before, true)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
	chart = Chart.new()
	chart.size = Vector2(1280, 720)
	root.add_child(chart)
	await process_frame
	var v := sqrt(MU / (R + ALTITUDE))
	var ship := vehicle(ALTITUDE, [0.0, 0.0, -v])
	var original := ship.snapshot()
	chart.present(ship)
	var solution = chart.coast
	var paths: PackedVector2Array = chart.traces[0].screen.duplicate()
	check("globe.start", [chart.camera_name(), chart.primary_name, chart.coast.kind], ["Inertial", "Vela", "Circular"])
	check("globe.zero", chart.coast.initial.lon_rad, 0.0)
	check("globe.air", chart._map.get_shader_parameter("air_height_m"), 80000.0)
	await _frame("desk")
	_wide()
	var centre := _centre()
	var radius := _radius()
	check("globe.fit", centre.distance_to(Vector2(640, 352.52)) < 0.1 and absf(radius - 232.15) < 0.1, true)
	var basis: Basis = chart._map.get_shader_parameter("to_fixed")
	check("globe.pole", [basis.x, basis.y, basis.z], [Vector3.FORWARD, Vector3.UP, Vector3.RIGHT])
	var image := await _frame("vela")
	if image:
		_surface(image, centre, radius)
	drag(Vector2(638, 242), Vector2(146, -96), MOUSE_BUTTON_RIGHT)
	check("globe.turn", chart._map.get_shader_parameter("to_fixed") != basis and chart.coast == solution, true)
	var tilt := await _frame("tilt")
	var camera: Basis = chart._map.get_shader_parameter("to_fixed")
	chart.frame_all()
	check("globe.restore", chart._map.get_shader_parameter("to_fixed") == basis and chart.traces[0].screen == paths, true)
	if image:
		await process_frame
		await RenderingServer.frame_post_draw
		check("globe.paused", root.get_texture().get_image().get_data() == image.get_data(), true)
	check("globe.ground", chart.cycle_camera(), "Ground track")
	var track := await _frame("track")
	if track:
		_seam(track)
		_landmarks(image, tilt, track, camera, centre, radius)
	var west: Vector2 = chart.project({"lon_rad":-PI + 0.01, "lat_rad":0.2})
	var east: Vector2 = chart.project({"lon_rad":PI - 0.01, "lat_rad":0.2})
	check("globe.dateline", chart.seam(west, east) and east.x > west.x, true)
	check("globe.time", chart.coast == solution and ship.snapshot() == original and not chart.pinned, true)
	check("globe.return", chart.cycle_camera(), "Inertial")
	# The standard Vela has zero spin. Exercise a rotating environment and
	# check both the surface and its light advance on a solved tick.
	var spinning := vehicle(ALTITUDE, [0.0, 0.0, -v], 0.00014)
	var sun: Vector3 = chart._map.get_shader_parameter("sun")
	spinning.advance(1.0)
	chart.present(spinning)
	var turn := Basis(Vector3.RIGHT, 0.00014)
	check("globe.epoch", chart.coast.world_s, 1.0)
	check("globe.spin", (turn * basis).is_equal_approx(chart._map.get_shader_parameter("to_fixed")), true)
	check("globe.light", (turn * sun).is_equal_approx(chart._map.get_shader_parameter("sun")), true)
	await _airless()
	chart.queue_free()
	await process_frame
	print("DONE ", checks)
	quit(1 if failures else 0)

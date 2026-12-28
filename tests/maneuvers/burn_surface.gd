extends "res://tests/projection/map_globe.gd"
## Match the 3D burn desk to the two local map projections at known latitudes
## and longitudes. Read the actual displayed pixels, including the plot ink.
const Desk = preload("res://client/maneuvers/desk.gd")
const Queue = preload("res://core/maneuvers/queue.gd")
const Reference = preload("res://core/astrodynamics/reference.gd")
const ORBIT := Vector2(-0.29, 0.38)
const LIGHT := Vector3(0.69, 0.59, 0.42)
var desk
var track: Image
var globe: Image
var track_origin: Vector2
var track_scale: float
var globe_origin: Vector2
var globe_radius: float


func _take(tag: String) -> Image:
	await process_frame
	await process_frame
	if DisplayServer.get_name() == "headless":
		return null
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("burn_surface.png." + tag, frame.save_png("res://reports/burn_surface_" + tag + ".png"), OK)
	return frame


# Ground track reserves space for its scale. Its centre can differ from
# the inertial globe, so keep each image with its own sampling geometry.
func _take_track(tag: String) -> void:
	track_origin = _centre()
	track_scale = _radius()
	track = await _take(tag)


# For this equatorial orbit, the plane view faces +X. Apply the two
# commanded camera angles independently of Lens.project and its stored axes.
func _orientation(angles: Vector2) -> Basis:
	var right := Vector3(-sin(angles.x), 0, -cos(angles.x))
	var up := Vector3.UP.rotated(right, angles.y)
	return Basis(right, up, right.cross(up))


func _fixed(lon: float, lat: float) -> Vector3:
	return Vector3(-sin(lat), cos(lat)*cos(lon), -cos(lat)*sin(lon))


func _compare(tag: String, frame: Image, basis: Basis) -> void:
	var here: Vector2 = desk.plot.global_position + desk.plot.size * 0.5
	var radius: float = desk.plot.size.y / desk.plot._camera.size
	var pairs: Array[Vector2] = []
	var mirrored: Array[Vector2] = []
	var pole: Array[Vector2] = []
	var day := 0.0
	var night := 0.0
	var lit_count := 0
	var dark_count := 0
	var light: Vector3 = basis * desk.plot._camera.basis.transposed() * LIGHT.normalized()
	for lat in range(-77, 78, 3):
		if absi(lat) < 10:
			continue # avoid the equatorial flight path and its handles
		for lon in range(-177, 180, 5):
			var uv := Vector2(deg_to_rad(lon), -deg_to_rad(lat))
			var n := _fixed(uv.x, -uv.y)
			var eye := basis.transposed() * n
			if eye.z < 0.5:
				continue
			var at := here + Vector2(eye.x, -eye.y) * radius
			var value := _relief(frame, at)
			pairs.append(Vector2(value, _relief(track, track_origin + uv*track_scale)))
			mirrored.append(Vector2(value, _relief(track, track_origin + Vector2(-uv.x,uv.y)*track_scale)))
			if n.x > 0.5:
				pole.append(Vector2(value, _relief(globe, globe_origin + Vector2(-n.z,-n.y)*globe_radius)))
			if n.dot(light) > 0.22:
				day += _sample(frame, at).get_luminance()
				lit_count += 1
			elif n.dot(light) < -0.22:
				night += _sample(frame, at).get_luminance()
				dark_count += 1
	var correct := _pearson(pairs)
	var wrong := _pearson(mirrored)
	print("SURFACE ", tag, " ", pairs.size(), " track ", correct, " reversed ", wrong,
		" pole ", _pearson(pole), " day ", lit_count, " night ", dark_count)
	check("burn_surface.track." + tag, pairs.size() > 400 and correct > 0.62, true)
	check("burn_surface.handed." + tag, correct > wrong + 0.26, true)
	if tag in ["orbit", "plane"]:
		check("burn_surface.globe." + tag, pole.size() > 250 and _pearson(pole) > 0.65, true)
	if tag == "edge":
		var difference := 0.0
		for latitude in range(14, 53):
			var v := deg_to_rad(latitude)
			var a := basis.transposed() * _fixed(deg_to_rad(-179.6), v)
			var b := basis.transposed() * _fixed(deg_to_rad(179.6), v)
			var left := _sample(frame, here + Vector2(a.x,-a.y)*radius)
			var right := _sample(frame, here + Vector2(b.x,-b.y)*radius)
			difference += absf(left.get_luminance() - right.get_luminance())
		check("burn_surface.wrap", difference / 39.0 < 0.07, true)
	if tag in ["turned", "spin"]:
		check("burn_surface.light." + tag, lit_count > 40 and dark_count > 40
			and day / lit_count > night / dark_count + 0.08, true)


func _angle(tag: String, angles: Vector2, spin := Basis.IDENTITY) -> void:
	var frame := await _take(tag)
	var basis := _orientation(angles)
	check("burn_surface.camera." + tag, desk.plot._camera.basis.is_equal_approx(basis), true)
	if frame:
		_compare(tag, frame, spin * basis)


func _switch_worlds() -> void:
	var env := System.environment("skein")
	var distance: float = env.radius_m + ALTITUDE
	var moon := Craft.new()
	var design := {"name":"Myra", "bay":"vertical", "parts":[
		{"id":1, "part_id":"pod", "parent":0, "transform":Transform3D.IDENTITY}]}
	check("burn_surface.moon", moon.configure(design, {"environment":env,
		"position_m":[0,distance,0], "velocity_mps":[0,0,-sqrt(env.mu/distance)]}), true)
	desk.present(moon, Queue.new())
	await _take("skein")
	check("burn_surface.airless", [desk.plot.primary_name,desk.plot._ground.shader.resource_path,
		desk.plot._ground.get_shader_parameter("world")], ["Skein","res://client/worlds/globe.gdshader",1])
	var ship := vehicle(ALTITUDE,[0.0,0.0,-sqrt(MU/(R+ALTITUDE))],0.00014)
	ship.reference = Reference.new(5000.0)
	check("burn_surface.advance", ship.advance(0.125), true)
	var before := ship.snapshot()
	var rotation := Basis(Vector3.RIGHT, 0.00014 * 5000.125)
	# Keep the fixed light at the same solved epoch on the comparison chart.
	desk.hide()
	chart.show()
	chart.present(ship)
	chart.cycle_camera()
	await _take_track("spin_track")
	chart.hide()
	desk.show()
	desk.present(ship, Queue.new())
	await _angle("spin", ORBIT, rotation)
	check("burn_surface.rotates", desk.plot._ground.get_shader_parameter("to_fixed").is_equal_approx(rotation), true)
	check("burn_surface.sun", desk.plot._ground.get_shader_parameter("sun").is_equal_approx(LIGHT.normalized()), true)
	check("burn_surface.solved", desk.plot.coast.world_s == 5000.125 and before == ship.snapshot(), true)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
	var ship := vehicle(ALTITUDE,[0.0,0.0,-sqrt(MU/(R+ALTITUDE))])
	var before := ship.snapshot()
	var queue := Queue.new()
	var schedule := queue.snapshot()
	chart = Chart.new()
	chart.size = Vector2(1280,720)
	root.add_child(chart)
	await process_frame
	chart.present(ship)
	_wide()
	check("burn_surface.flat", chart.cycle_camera(), "Ground track")
	await _take_track("track")
	check("burn_surface.inertial", chart.cycle_camera(), "Inertial")
	var pin: Vector2 = chart.SCRUB.position + chart.SCRUB.size * Vector2(0.25,0.5)
	button(pin, MOUSE_BUTTON_LEFT, true)
	button(pin, MOUSE_BUTTON_LEFT, false)
	check("burn_surface.pin", chart.pinned and chart.probe.time_s == chart.end_s * 0.25, true)
	var selected: Dictionary = chart.probe.duplicate(true)
	var epoch: float = chart.coast.epoch_s + selected.time_s
	globe_origin = _centre()
	globe_radius = _radius()
	globe = await _take("map")
	chart.hide()
	desk = Desk.new()
	desk.position = Vector2(0,76)
	desk.size = Vector2(1280,724)
	root.add_child(desk)
	desk.present(ship, queue)
	desk.new_burn(epoch)
	await _angle("orbit", ORBIT)
	check("burn_surface.draft", desk.dirty and desk.plot.marker.epoch_s == epoch and desk.trace.fuel_kg == 0.0, true)
	check("burn_surface.handles", desk.plot.handles.size(), 6)
	var draft: Dictionary = desk.editing.duplicate()
	var trace: Dictionary = desk.trace
	desk.plot.next_view()
	await _angle("plane", Vector2.ZERO)
	desk.plot.next_view()
	await _angle("edge", Vector2(0,PI/2))
	check("burn_surface.behind", desk.plot.behind([0.0,R,0.0]) and not desk.plot.behind([0.0,-R,0.0]), true)
	drag(Vector2(160,310), Vector2(97,-95), MOUSE_BUTTON_LEFT)
	await _angle("turned", Vector2(-97*0.008, PI/2-95*0.008))
	check("burn_surface.preserved", is_same(trace,desk.trace) and draft == desk.editing and desk.dirty, true)
	check("burn_surface.manual", not queue.active() and schedule == queue.snapshot() and before == ship.snapshot(), true)
	desk.hide()
	chart.show()
	await process_frame
	check("burn_surface.return", chart.pinned and chart.probe == selected, true)
	chart.hide()
	desk.show()
	await _switch_worlds()
	chart.queue_free()
	desk.queue_free()
	await process_frame
	print("DONE ", checks)
	quit(1 if failures else 0)

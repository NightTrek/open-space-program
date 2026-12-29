extends "res://tests/docking_day.gd"
## A distant pair can still fit on screen after its far clip plane has
## collapsed. Build paused ships with Workshop operations, then use the
## live pairing controls to check each camera's projection and framing.
const Observer = preload("res://client/berthing/observer.gd")


func _depth(camera: Camera3D) -> bool:
	var p := camera.get_camera_projection()
	if not camera.get_camera_transform().is_finite() or not is_finite(camera.far) \
			or not (0.0 < camera.near and camera.near < camera.far):
		return false
	if not (p.x.is_finite() and p.y.is_finite() and p.z.is_finite() and p.w.is_finite()):
		return false
	# The two depth planes have equations w ± z in clip space. Inspect
	# their normals before normalization or intersection with other planes.
	for side in [-1.0, 1.0]:
		var normal := Vector3(p.x.w + side * p.x.z, p.y.w + side * p.y.z, p.z.w + side * p.z.z)
		if not normal.is_finite() or normal.length_squared() == 0.0:
			return false
	return true


func _framed(eye: Observer) -> bool:
	var camera := eye.camera
	var inverse := camera.get_camera_transform().affine_inverse()
	for hull in eye.hulls:
		for i in 8:
			var point: Vector3 = hull.global_transform * hull.bounds.get_endpoint(i)
			var depth := -(inverse * point).z
			if not is_finite(depth) or depth < camera.near or depth > camera.far:
				return false
			var pixel := camera.unproject_position(point)
			if not pixel.is_finite() or not Rect2(Vector2.ZERO, eye.size).has_point(pixel):
				return false
			if eye.mode == 0 and (pixel.y < 70.0 or pixel.y > eye.size.y - 36.0):
				return false
	return eye.hulls.size() == 2


func _observe(tag: String, eye: Observer, mode: String, distant: bool) -> void:
	var port := mode == "Port"
	check(tag + ".view", eye.is_visible_in_tree() and Observer.MODES[eye.mode] == mode
		and eye._screen.is_visible_in_tree() and eye.camera.current and eye._world._key.shadow_enabled
		and eye.hulls.size() == 2 and eye.hulls[0].visible != port and eye.hulls[1].visible, true)
	check(tag + ".depth", _depth(eye.camera), true)
	if port:
		check(tag + ".axis", eye.camera.basis.z.dot(-eye.faces[0].basis.y) > 0.99999
			and eye.project(0).distance_to(eye.size * 0.5) < 0.01, true)
		# The distant collar is beyond the axial sight. The nearby one
		# must remain visible between the readouts and the footer.
		var target := eye.project(1)
		var depth: float = eye.camera.basis.z.dot(eye.camera.position - eye.faces[1].origin)
		var sight := Rect2(Vector2(24, 62), eye.size - Vector2(48, 106))
		if distant:
			check(tag + ".target", is_finite(depth) and depth < 0.0 and target == Vector2.INF, true)
		else:
			check(tag + ".target", target.is_finite() and sight.has_point(target)
				and depth > eye.camera.near and depth < eye.camera.far, true)
	else:
		check(tag + ".fit", _framed(eye), true)


func _pads(distant: bool) -> bool:
	var shop = app.session
	if not shop.library.bench.place("haven_125", 1, "top"):
		return false
	for east in [-2.0 if distant else 1.99975, 2.0]:
		var pad := {"lat_rad": 0.0, "lon_rad": deg_to_rad(east), "azimuth_rad": PI * 0.5}
		if not shop.place_pad(shop.launch_site().key, pad) or not shop.rollout() \
				or not line.command("cut") or not line.command("secure"):
			return false
	return line.select(0) and line.flights.size() == 2 and line.clock_s == 0.0


func _pair(tag: String, distant: bool) -> void:
	var ships := line.companions()
	var original := line.snapshot().duplicate(true)
	app.show_page("Range")
	await process_frame
	await process_frame
	deck = app.panels.Range
	check(tag + ".compact", app.get_node("FlightView").is_visible_in_tree(), true)
	await press(KEY_F3)
	check(tag + ".details", deck.get_node("Flights").is_visible_in_tree(), true)
	await click("Range/Flights")
	await click("Range/Report/Live")
	var form = app.get_node_or_null(ROOT + "Pairing")
	var ready: bool = form and form.is_visible_in_tree() and form.preview and form.preview.primary == ships[0] \
		and form.preview.target == ships[1] and not form.get_node("Confirm").disabled
	check(tag + ".preview", ready, true)
	if not ready:
		return
	var distance: float = form.preview.view().distance_m
	check(tag + ".distance", distance > 110000.0 if distant else (distance > 6.0 and distance < 8.0), true)
	check(tag + ".passive", line.snapshot() == original and line.control_owner() == "manual", true)
	_observe(tag + ".preview", form.get_node("Preview"), "Exterior", distant)
	await click(FORM + "Confirm")
	var page = app.get_node_or_null(ROOT + "Flight")
	var paired: bool = page and page.is_visible_in_tree() and page.pair == line.berthing() \
		and line.berth_ids() == [1, 2] and line.control_owner() == "berthing" and page.reading.distance_m == distance
	check(tag + ".confirmed", paired, true)
	if not paired:
		return
	check(tag + ".hardware", line.companions() == ships and ships[0].snapshot() == original.flights[0].bodies[0]
		and ships[1].snapshot() == original.flights[1].bodies[0] and line.clock_s == 0.0, true)
	var committed := line.snapshot().duplicate(true)
	_observe(tag + ".confirmed", page.eye, "Exterior", distant)
	for mode in ["Port", "Chase", "Exterior"]:
		await click(PILOT + mode)
		var id: String = tag + "." + mode.to_lower()
		_observe(id, page.eye, mode, distant)
		check(id + ".state", line.companions() == ships and line.snapshot() == committed
			and not deck.busy() and deck.rate == 0.0, true)


func _practice(eye: Observer, name: String, gap: float, right: float, up: float, outside: bool) -> void:
	var tag := "observer.practice." + name
	var stand := Line.new()
	var ready := stand.rehearse({}, {}, 2, 2, {"gap_m": gap, "right_m": right, "up_m": up})
	check(tag + ".setup", ready, true)
	if not ready:
		return
	var pair := stand.berthing()
	var before := pair.snapshot()
	eye.sync(pair, pair.view())
	eye.select(1)
	await process_frame
	var c := eye.camera
	var local: Vector3 = c.get_camera_transform().affine_inverse() * eye.faces[1].origin
	var d := -local.z
	var half := d * tan(deg_to_rad(c.fov * 0.5))
	var side := absf(local.x) > half * eye.size.aspect()
	check(tag + ".target", eye._screen.is_visible_in_tree() and c.current and local.is_finite()
		and d > 0.0 and (side == outside) and eye.mode == 1 and not eye.hulls[0].visible
		and eye.project(0).distance_to(eye.size * 0.5) < 0.01, true)
	check(tag + ".depth", _depth(c), true)
	# Both lateral fixtures have a collar whose depth range spans the eye,
	# even though its entire projected footprint is beyond the side edge.
	if outside:
		check(tag + ".clearance", d < eye.state.b.radius_m and absf(local.x) > 100000.0, true)
	else:
		var within := Rect2(Vector2.ZERO, eye.size).has_point(eye.project(1))
		check(tag + ".clearance", within and c.near < d and d < c.far, true)
	check(tag + ".passive", pair.snapshot() == before and stand.clock_s == 0.0, true)


func _port() -> void:
	var eye := Observer.new()
	root.add_child(eye)
	eye.size = Vector2(890, 542)
	await process_frame
	await _practice(eye, "right", 7896.0, -110000.0, 0.0, true)
	await _practice(eye, "left", -7898.42, 110000.0, 0.0, true)
	await _practice(eye, "forward", 7896.0, 110000.0, 0.0, false)
	await _practice(eye, "lunar", 6800000.0, 0.0, 0.0, false)
	await _practice(eye, "close", -1.288427, -0.0925, 0.072034, false)
	eye.queue_free()
	await process_frame


func _shoulder() -> void:
	app = preload("res://client/berthing/view.gd").new()
	root.add_child(app)
	var eye: Observer = app.eye
	var camera := eye.camera
	for gap: float in [1.0e9, 4.5e10, 40.0]:
		var tag := "observer.shoulder." + String.num(gap, 0)
		var stand := Line.new()
		var ready := stand.rehearse({}, {}, 2, 2, {"gap_m": gap, "right_m": 0.0, "up_m": 0.0})
		check(tag + ".setup", ready, true)
		if not ready:
			continue
		var pair := stand.berthing()
		var telemetry := pair.view().duplicate(true)
		var before := stand.snapshot().duplicate(true)
		app.present(pair)
		await process_frame
		var poses := eye.hulls.map(func(h): return h.global_transform)
		var faces := eye.faces.duplicate()
		var pilot := eye.hulls[0]
		# The default Exterior and Chase views share the same orbit direction.
		var shoulder: Vector3 = poses[0] * pilot.bounds.get_center() + camera.basis.z * pilot.bounds.size.length() * 1.34
		await click("Console/Chase")
		check(tag + ".chase", eye.mode == 3 and camera.current and eye._world._key.shadow_enabled
			and eye.hulls.all(func(h): return h.visible) and _framed(eye), true)
		check(tag + ".eye", camera.position.distance_to(shoulder) < 0.0001 and pilot.global_transform == poses[0]
			and (gap != 40.0 or eye.hulls[1].global_transform == poses[1]), true)
		var p := camera.get_camera_projection()
		var front := (p.w.w + p.w.z) / (p.z.w + p.z.z) if p.z.w != -p.z.z else -1.0
		var back := (p.w.w - p.w.z) / (p.z.w - p.z.z) if p.z.w != p.z.z else -1.0
		var depths := _depth(camera) and front > 0.0 and is_finite(back)
		var rays := true
		for i in 2:
			var hull := eye.hulls[i]
			var pose: Transform3D = poses[i]
			var face: Vector3 = faces[i].origin
			rays = rays and camera.unproject_position(face).distance_to(eye.project(i)) < 0.01
			for j in 9:
				var local := hull.bounds.get_endpoint(j) if j < 8 else pose.affine_inverse() * face
				var original := pose * local if j < 8 else face
				var shown := hull.global_transform * local
				var depth := camera.basis.z.dot(camera.position - shown)
				depths = depths and front < depth and depth < back
				rays = rays and camera.unproject_position(original).distance_to(camera.unproject_position(shown)) < 0.01
		check(tag + ".planes", depths, true)
		check(tag + ".rays", rays, true)
		var steady := eye.state == telemetry and stand.snapshot() == before
		await click("Console/Exterior")
		_observe(tag + ".return", eye, "Exterior", false)
		check(tag + ".restore", eye.faces == faces and eye.hulls.map(func(h): return h.global_transform) == poses, true)
		check(tag + ".passive", steady and eye.state == telemetry and pair.view() == telemetry
			and absf(telemetry.distance_m - gap) < 0.0001 and stand.snapshot() == before, true)
		# Orbit behind the chaser. Both ships fit down this line of sight.
		var start := eye.get_global_rect().get_center()
		var motion := InputEventMouseMotion.new()
		motion.relative = Vector2(-97, -60)
		motion.position = start + motion.relative
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		for down in [true, false]:
			var button := InputEventMouseButton.new()
			button.button_index = MOUSE_BUTTON_LEFT
			button.position = start if down else motion.position
			button.pressed = down
			root.push_input(button, true)
			if down:
				root.push_input(motion, true)
		await process_frame
		check(tag + ".orbit", eye.mode == 0 and camera.current and pilot.global_transform == poses[0]
			and camera.basis.z.dot(-eye.faces[0].basis.y) > 0.99999, true)
		var footprint := Rect2()
		var in_view := _depth(camera) and eye.hulls.all(func(h): return h.is_visible_in_tree())
		for actor in eye.hulls:
			for corner in 8:
				var point: Vector3 = actor.global_transform * actor.bounds.get_endpoint(corner)
				in_view = in_view and camera.is_position_in_frustum(point)
				if actor == pilot:
					var pixel := camera.unproject_position(point)
					footprint = footprint.expand(pixel) if corner else Rect2(pixel, Vector2.ZERO)
		check(tag + ".frustum", in_view and _framed(eye), true)
		# Even the 14 px chaser port marker should fit inside the hull's projected span.
		check(tag + ".foreground", minf(footprint.size.x, footprint.size.y) >= 14.0, true)
		check(tag + ".unchanged", eye.state == telemetry and pair.view() == telemetry and stand.snapshot() == before, true)
	await _lateral(eye, "observer.shoulder.offscreen", 1.0)
	await _lateral(eye, "observer.shoulder.distant", 1000.0)
	app.queue_free()
	await process_frame


func _lateral(eye: Observer, tag: String, factor: float) -> void:
	# Keep the same off-axis sight line. In the first case the original
	# receiver fits in depth. In the second it needs a scaled model.
	var camera := eye.camera
	var lateral := Line.new()
	var offset := {"gap_m": 199225178.0 * factor, "right_m": -979953738.0 * factor, "up_m": 0.0}
	var accepted := lateral.rehearse({}, {}, 2, 2, offset)
	check(tag + ".setup", accepted, true)
	if accepted:
		var operation := lateral.berthing()
		var reading := operation.view().duplicate(true)
		var snapshot := lateral.snapshot().duplicate(true)
		app.present(operation)
		await process_frame
		var target: Vector3 = eye.faces[1].origin
		var receiver := eye.hulls[1].global_transform
		var chaser := eye.hulls[0]
		var pose := chaser.global_transform
		var seat := pose * chaser.bounds.get_center() + camera.basis.z * chaser.bounds.size.length() * 1.34
		await click("Console/Chase")
		check(tag + ".eye", eye.mode == 3 and camera.current and eye._world._key.shadow_enabled
			and chaser.is_visible_in_tree() and chaser.global_transform == pose and camera.position.distance_to(seat) < 0.0001, true)
		var pixel := camera.unproject_position(target)
		check(tag + ".target", camera.basis.z.dot(camera.position - target) > 0.0
			and pixel.is_finite() and not Rect2(Vector2.ZERO, eye.size).has_point(pixel), true)
		var shown: Vector3 = eye.faces[1].origin
		var depth := camera.basis.z.dot(camera.position - shown)
		check(tag + ".bearing", camera.position.direction_to(target).dot(camera.position.direction_to(shown)) > 0.99999
			and depth > camera.near and depth < camera.far and (factor != 1.0 or eye.hulls[1].global_transform == receiver), true)
		var framed := _depth(camera)
		for i in 8:
			framed = framed and camera.is_position_in_frustum(pose * chaser.bounds.get_endpoint(i))
		check(tag + ".planes", framed, true)
		var passive := eye.state == reading and operation.view() == reading and lateral.snapshot() == snapshot
		await click("Console/Exterior")
		check(tag + ".restore", eye.mode == 0 and eye.hulls[1].global_transform == receiver and eye.faces[1].origin == target, true)
		check(tag + ".passive", passive and eye.state == reading and operation.view() == reading
			and lateral.snapshot() == snapshot, true)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("observer_port") or args.has("observer_shoulder"):
		if args.has("observer_shoulder"):
			await _shoulder()
		else:
			await _port()
		print("DONE ", count)
		quit(1 if failed else 0)
		return
	var distant := not OS.get_cmdline_user_args().has("observer_near")
	var tag := "observer.far" if distant else "observer.near"
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
	var boot := change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	check(tag + ".sandbox", boot, OK)
	if boot == OK:
		await scene_changed
		await process_frame
		app = current_scene
		line = app.session.line
		var ready := _pads(distant)
		check(tag + ".pads", ready, true)
		if ready:
			await _pair(tag, distant)
	print("DONE ", count)
	quit(1 if failed else 0)

extends SceneTree
## SIM-01 snapshot playback. Also exercises viewport input and actual rendered pixels.

const AirArt = preload("res://client/air_art/view.gd")
const DECKS := [
	{"id": "cairn", "center_m": [0, 0, 8], "length_m": 520, "width_m": 68, "heading_deg": 0},
	{"id": "shoal", "center_m": [5600, -1800, 8], "length_m": 520, "width_m": 68, "heading_deg": 0},
	{"id": "alder", "center_m": [6900, 1300, 8], "length_m": 520, "width_m": 68, "heading_deg": 0}
]
var checks := 0
var failures := 0


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	checks += 1
	if not ok:
		failures += 1
	print("CASE ", JSON.stringify({"id": "AIR-ART." + id, "ok": ok, "expected": expected,
		"actual": actual, "tolerance": 0.0}))


func _initialize() -> void:
	run.call_deferred()


func click(p: Vector2, key: MouseButton, double := false, down := true) -> void:
	var e := InputEventMouseButton.new()
	e.position = p
	e.button_index = key
	e.pressed = down
	e.double_click = double
	root.push_input(e, true)


func inspect(view: Control) -> void:
	var initial: Transform3D = view.camera.transform
	var p := Vector2(618, 380)
	click(Vector2(90, 370), MOUSE_BUTTON_WHEEL_UP)
	check("ignore_instruments", view.camera.transform == initial, true)
	click(p, MOUSE_BUTTON_WHEEL_UP)
	check("zoom", view.camera.position.distance_to(view.plane.position) <
		initial.origin.distance_to(view.plane.position), true)
	click(p, MOUSE_BUTTON_LEFT)
	var motion := InputEventMouseMotion.new()
	motion.position = p + Vector2(150, 16)
	motion.relative = motion.position - p
	root.push_input(motion, true)
	click(motion.position, MOUSE_BUTTON_LEFT, false, false)
	check("orbit", not view.camera.basis.is_equal_approx(initial.basis), true)
	click(p, MOUSE_BUTTON_LEFT, true)
	click(p, MOUSE_BUTTON_LEFT, false, false)
	check("reset", view.camera.transform.is_equal_approx(initial), true)
	view.hide()
	click(p, MOUSE_BUTTON_WHEEL_UP)
	view.show()
	check("inactive", view.camera.transform.is_equal_approx(initial), true)
	for i in 14:
		click(p, MOUSE_BUTTON_WHEEL_UP)
	check("close_up", view.camera.position.distance_to(view.plane.position) < 6.0, true)
	for i in 30:
		click(p, MOUSE_BUTTON_WHEEL_DOWN)
	check("wide", view.camera.position.distance_to(view.plane.position) > 160.0, true)
	click(p, MOUSE_BUTTON_LEFT, true)
	click(p, MOUSE_BUTTON_LEFT, false, false)


func capture(id: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("png." + id, frame.save_png("res://reports/air-" + id + ".png"), OK)
	# Count hull paint or gauge accents inside the opening between cockpit overlays.
	var paint := 0
	var sky := 0
	for x in range(302, 936, 4):
		for y in range(90, 655, 4):
			var c := frame.get_pixel(x, y)
			if c.r > 0.54 and c.g < c.r * 0.83 and c.b < c.r * 0.44:
				paint += 1
			if c.b > 0.45 and c.b > c.r * 1.15:
				sky += 1
	check("livery." + id, paint > 20, true)
	check("environment." + id, sky > 90, true)


# Sample two default guidance tracks in Godot x/z metres. A ridge intersecting
# a track would show land under the aircraft on a simulated water landing.
func water_corridor(view: Control, samples: Array) -> bool:
	for island in view.islands.get_children():
		var bounds: AABB = island.get_aabb()
		if not bounds.has_volume():
			return false
		for point in samples:
			var start: Vector3 = Vector3(point.x, 0, point.y) - island.position
			var finish := start + Vector3.UP * 2400
			if bounds.intersects_segment(start, finish) == null:
				continue
			var faces: PackedVector3Array = island.mesh.get_faces()
			for i in range(0, faces.size(), 3):
				if Geometry3D.segment_intersects_triangle(start, finish, faces[i], faces[i+1], faces[i+2]) != null:
					return false
	return true


func run() -> void:
	var state := {"decks": DECKS.duplicate(true), "position_m": [-223.6, 0, 9.847],
		"attitude": [0, 0, 0, 1], "aileron": 0, "flaps": 0, "elevator": 0, "rudder": 0, "gear": 1,
		"prop_angle_rad": 0, "rpm": 0, "equipment_kg": 120, "elapsed_s": 0.0,
		"surface": "deck", "ground_speed_mps": 0, "airspeed_mps": 0, "wind_mps": [0, 0, 0]}
	var frozen := state.duplicate(true)
	var view := AirArt.new()
	view.present(state)
	root.add_child(view)
	await process_frame
	check("snapshot_unchanged", state == frozen, true)
	check("launch", view.plane.position.is_equal_approx(Vector3(0, 9.847, 223.6)), true)
	check("runways", view.decks.get_child_count(), 3)
	check("destination", view.decks.get_child(1).position == Vector3(1800, 8, -5600), true)
	check("wheel", is_equal_approx(view.plane.gear[0].position.y, -1.9), true)
	check("loaded", view.plane.pod.visible, true)
	check("islands", view.islands.get_child_count() > 0, true)
	check("shoal_corridor", water_corridor(view, [Vector2(254, -683), Vector2(472, -1022),
		Vector2(1047, -1920), Vector2(1388, -2452), Vector2(1631, -2873), Vector2(1784, -3860)]), true)
	check("alder_corridor", water_corridor(view, [Vector2(-358, -845), Vector2(-472, -1022),
		Vector2(-896, -1685), Vector2(-1161, -2175), Vector2(-1291, -3284), Vector2(-1300, -6042)]), true)
	state.merge({"compression_m": 0.053, "deck_id": "cairn"}, true)
	view.present(state)
	check("suspension", is_equal_approx(view.plane.gear[0].global_position.y, 8.0), true)
	check("chase", view.mode, "chase")
	inspect(view)
	await capture("departure")
	check("first_person", view.cycle_camera(), "cockpit")
	check("dashboard", view.plane.cabin.visible and not view.plane.shell.visible, true)
	await capture("cockpit")
	check("exterior", view.cycle_camera(), "external")
	check("canopy", not view.plane.cabin.visible and view.plane.shell.visible, true)
	await capture("exterior")
	check("loop", view.cycle_camera(), "chase")
	var roll := deg_to_rad(26) * 0.5
	state.merge({"position_m": [1850, -460, 265], "attitude": [sin(roll), 0, 0, cos(roll)],
		"surface": "air", "ground_speed_mps": 74, "airspeed_mps": 73, "gear": 0,
		"aileron": 0.7, "elevator": 0.4, "rudder": 0.1, "flaps": 0.25, "elapsed_s": 35,
		"equipment_kg": 0, "rpm": 1910, "prop_angle_rad": 0.92}, true)
	view.present(state)
	check("bank_right", view.plane.basis.x.y < -0.4, true)
	check("kinematics", view.plane.position == Vector3(460, 265, -1850), true)
	check("stow", is_equal_approx(view.plane.gear[1].position.y, -0.45), true)
	check("jettison", view.plane.pod.visible, false)
	check("propellers", is_equal_approx(view.plane.props[0].rotation.z,
		-view.plane.props[1].rotation.z) and absf(view.plane.props[0].rotation.z) > 0.9, true)
	check("right_roll", view.plane.ailerons[0].rotation.x > 0 and
		view.plane.ailerons[1].rotation.x < 0, true)
	check("trailing_edges", view.plane.flaps[0].rotation.x > 0 and
		view.plane.elevator.rotation.x < 0 and view.plane.rudder.rotation.y > 0, true)
	await capture("bank")
	view.set_camera("external")
	await capture("transit")
	state.merge({"position_m": [4850, -1800, 52], "attitude": [0, 0, 0, 1], "gear": 1, "flaps": 1,
		"ground_speed_mps": 45, "airspeed_mps": 46, "elapsed_s": 94, "rpm": 1400}, true)
	view.set_camera("cockpit")
	view.present(state)
	await capture("final")
	view.set_camera("chase")
	await capture("arrival")
	var q := -sin(PI / 4.0)
	state.merge({"position_m": [5200, -2600, 1.05], "gear": 0, "surface": "water",
		"ground_speed_mps": 24, "elapsed_s": 112, "attitude": [0, 0, q, -q]}, true)
	view.present(state)
	check("east", (-view.plane.basis.z).is_equal_approx(Vector3.RIGHT), true)
	check("wake", view.water.get_shader_parameter("wake_speed") > 0.0, true)
	await capture("water")
	state.decks[2].heading_deg = 90
	view.present(state)
	check("turn_deck", (-view.decks.get_child(2).basis.z).is_equal_approx(Vector3.RIGHT), true)
	view.present(frozen)
	check("rewind", view.plane.pod.visible and view.water.get_shader_parameter("wake_speed") == 0, true)
	check("deck_restore", view.decks.get_child(2).basis.is_equal_approx(Basis.IDENTITY), true)
	print("DONE ", checks)
	quit(1 if failures else 0)

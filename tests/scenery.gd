extends SceneTree

const Flight = preload("res://client/flight_art/view.gd")
const EXAMPLE := {
	"stages": [
		{"dry_kg": 3000, "fuel_kg": 20000, "thrust_n": 480000, "exhaust_mps": 3200, "area_m2": 8},
		{"dry_kg": 800, "fuel_kg": 5700, "thrust_n": 105000, "exhaust_mps": 3500, "area_m2": 4},
	],
	"payload_kg": 900, "parachute_area_m2": 400
}
var checks := 0
var failures := 0


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	checks += 1
	if not ok:
		failures += 1
	print("CASE ", JSON.stringify({"id": "ART-01." + id, "ok": ok, "expected": expected,
		"actual": actual, "tolerance": 0.0}))


func _initialize() -> void:
	journey.call_deferred()


func capture(id: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("render." + id, frame.save_png("res://reports/art-" + id + ".png"), OK)
	# A broken viewport that displays only the ocean or the clear color must fail.
	# Warm paint on the hull or recovery canopy stays inside the central corridor.
	var warm_pixels := 0
	for x in range(500, 720, 4):
		for y in range(120, 650, 4):
			var color := frame.get_pixel(x, y)
			if color.r > 0.53 and color.g < 0.67 * color.r and color.b < 0.50 * color.r:
				warm_pixels += 1
	check("paint." + id, warm_pixels > 0, true)


func click(position: Vector2, button: MouseButton, double := false, down := true) -> void:
	var event := InputEventMouseButton.new()
	event.position = position
	event.button_index = button
	event.double_click = double
	event.pressed = down
	root.push_input(event, true)


func inspect(view: Control) -> void:
	var initial: Transform3D = view.camera.transform
	var here := Vector2(617, 385)
	click(Vector2(50, 300), MOUSE_BUTTON_WHEEL_UP)
	check("ignore_sidebar", view.camera.transform == initial, true)
	click(here, MOUSE_BUTTON_WHEEL_UP)
	check("wheel", view.camera.position.length() < initial.origin.length(), true)
	click(here, MOUSE_BUTTON_LEFT)
	var motion := InputEventMouseMotion.new()
	motion.position = here + Vector2(128, 0)
	motion.relative = Vector2(128, 0)
	root.push_input(motion, true)
	click(motion.position, MOUSE_BUTTON_LEFT, false, false)
	check("drag", not view.camera.basis.is_equal_approx(initial.basis), true)
	click(here, MOUSE_BUTTON_LEFT, true)
	click(here, MOUSE_BUTTON_LEFT, false, false)
	check("reset", view.camera.transform.is_equal_approx(initial), true)
	view.interactive = false
	click(here, MOUSE_BUTTON_WHEEL_DOWN)
	check("read_only_camera", view.camera.transform.is_equal_approx(initial), true)
	view.interactive = true
	for i in 12:
		click(here, MOUSE_BUTTON_WHEEL_UP)
	check("detail", view.camera.position.length() < initial.origin.length() / 2.4, true)
	for i in 24:
		click(here, MOUSE_BUTTON_WHEEL_DOWN)
	check("distant", view.camera.position.length() > initial.origin.length() / 0.55, true)
	click(here, MOUSE_BUTTON_LEFT, true)
	click(here, MOUSE_BUTTON_LEFT, false, false)


func journey() -> void:
	var view = Flight.new()
	root.add_child(view)
	view.set_design(EXAMPLE)
	var state := {"altitude_m": 0.0, "speed_mps": 0.0, "pitch_deg": 0.0, "stage": 0,
		"elapsed_s": 0.0, "throttle": 0.0, "phase": "pad", "fuel_kg": 25700.0}
	var original := state.duplicate(true)
	view.present(state)
	check("read_only", state, original)
	check("deck", view.deck.visible, true)
	check("stack", view.stages.size(), 2)
	check("no_fire", view.plume.visible, false)
	inspect(view)
	await capture("pad")
	state.merge({"phase":"ascent", "elapsed_s":1, "throttle":1, "altitude_m":3}, true)
	view.present(state)
	check("vapor", view.vapor.visible, true)
	await capture("launch")
	state.merge({"phase":"ascent", "elapsed_s":8, "throttle":1, "altitude_m":60}, true)
	view.present(state)
	check("lift", view.plume.visible, true)
	check("clear_vapor", view.vapor.visible, false)
	state.merge({"pitch_deg":47, "elapsed_s":89, "altitude_m":34500}, true)
	view.present(state)
	state.merge({"stage":1, "pitch_deg":48, "elapsed_s":90, "altitude_m":35000}, true)
	view.present(state)
	check("separation", view.stages[0].get_parent() == view.rocket, false)
	check("pitch", is_equal_approx(view.rocket.rotation.z, -deg_to_rad(48)), true)
	check("clear_of_deck", view.deck.visible, false)
	check("detached", view.stages[0].visible, true)
	state.elapsed_s += 1.0
	view.present(state)
	await capture("stage")
	state.merge({"phase":"orbit", "throttle":0, "pitch_deg":90, "elapsed_s":400, "altitude_m":150000}, true)
	view.present(state)
	check("coast", view.plume.visible, false)
	check("spent", view.stages[0].visible, false)
	await capture("orbit")
	state.merge({"phase":"reentry", "stage":2, "elapsed_s":900, "altitude_m":25000,
		"speed_mps":2600, "vertical_mps":-800, "horizontal_mps":2474}, true)
	view.present(state)
	check("shield", view.plasma.visible, true)
	check("jump_no_stale_stage", view.stages[1].visible, false)
	await capture("entry")
	state.merge({"phase":"descent", "chute_fraction":1, "speed_mps":8, "altitude_m":800}, true)
	view.present(state)
	check("canopy", view.chute.visible, true)
	check("cool", view.plasma.visible, false)
	await capture("chute")
	state.merge({"phase":"landed", "elapsed_s":1010, "altitude_m":0}, true)
	view.present(state)
	check("splash", view.wake.visible, true)
	check("collapse", view.chute.visible, false)
	await capture("splash")
	view.present(original)
	check("rewind", view.stages[0].get_parent() == view.rocket, true)
	check("stow", view.chute.visible, false)
	var modified := EXAMPLE.duplicate(true)
	modified.stages[0].area_m2 = 0.0
	view.set_design(modified)
	check("no_datum", view.camera.transform.is_finite(), true)
	modified.stages.clear()
	view.set_design(modified)
	check("bare_payload", view.stages.size(), 0)
	print("DONE ", checks)
	quit(1 if failures else 0)

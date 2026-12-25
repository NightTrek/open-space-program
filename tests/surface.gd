extends SceneTree
# WORLD-02. Exercise the exact surface controller, save shape and rendered scene.
const Expedition = preload("res://core/surface/expedition.gd")
const Page = preload("res://client/surface/surface.gd")
var count := 0
var failed := false
var page: Page
var time_s := 0.0
var changes := 0
var _clicks := {}


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "WORLD-02." + id, "ok": ok,
			"expected": expected, "actual": actual, "tolerance": 0.0}))


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var trip := Expedition.new()
	check("wet_mass", trip.mass_kg(), 900.0)
	check("start_radar", trip.radar_m(), 90.0)
	trip.advance(30.0)
	check("contact", trip.state.phase, "landed")
	check("arrested", trip.state.vertical_mps, 0.0)
	check("soft", trip.state.impact_mps < 1.0, true)
	check("fuel_used", trip.state.fuel_kg < 300, true)
	var landed := trip.mass_kg()
	check("exit", trip.command("eva"), true)
	check("pilot_custody", trip.craft_mass_kg(), landed - 100)
	check("measurement", trip.command("survey"), true)
	check("core", trip.command("sample"), true)
	check("sample_mass", trip.state.sample_kg, 0.8)
	check("seal", trip.command("sample"), false)
	check("deploy", trip.command("beacon"), true)
	check("single_kit", trip.command("beacon"), false)
	var save = JSON.parse_string(JSON.stringify(trip.snapshot(), "", true, true))
	var copy := Expedition.new()
	check("restore", copy.restore(save), true)
	check("restored_contact", copy.state.phase, "eva")
	check("boarding", copy.command("board"), true)
	check("custody", is_equal_approx(copy.craft_mass_kg(), landed + 0.8 - 5.0), true)
	check("launch", copy.command("ascend"), true)
	copy.advance(30.0)
	check("handoff", copy.state.phase, "departed")
	var peak_fuel: float = copy.state.fuel_kg
	check("turn_back", copy.command("reland"), true)
	copy.advance(1.0)
	check("coast_up", copy.state.y > 90.0 and copy.state.phase == "descent", true)
	copy.advance(60.0)
	check("reland", copy.state.phase, "landed")
	check("brake_cost", copy.state.fuel_kg < peak_fuel, true)
	check("case_kept", copy.state.stowed_kg, 0.8)
	var next := Expedition.new()
	check("revisit", next.configure(600.0, 300.0, copy.site_snapshot()), true)
	check("beacon_left", next.site_snapshot().beacons.size(), 1)
	check("survey_left", next.site_snapshot().surveys.size(), 1)
	next.advance(30.0)
	next.command("eva")
	check("no_duplicate", next.command("sample"), false)
	physics()
	validation(save)
	teams()
	await pilot()
	print("DONE ", count)
	quit(1 if failed else 0)


func physics() -> void:
	var trip := Expedition.new()
	check("gravity", absf(trip.gravity() - 1.35e11 / pow(300090.0, 2)) < 1e-12, true)
	check("cut", trip.command("cut"), true)
	trip.advance(1.0 / 60.0)
	check("freefall", absf(trip.state.vertical_mps + 5.0 + 1.35e11 / pow(300090.0, 2) / 60.0) < 1e-7, true)
	check("unpowered", trip.state.fuel_kg, 300.0)
	trip.command("throttle", 1.0)
	trip.advance(1.0)
	check("impulse", absf(trip.state.fuel_kg - (300.0 - 4500.0 / 3200.0)) < 1e-8, true)
	trip.advance(0.5, Vector2.RIGHT)
	check("translation", trip.state.vx > 0 and trip.state.x > 0, true)
	var replay := Expedition.new()
	check("resume_thrust", replay.restore(trip.snapshot()), true)
	for i in 12:
		replay.advance(0.025)
	trip.advance(0.3)
	check("tick_replay", replay.state.x, trip.state.x)
	check("tick_time", replay.state.tick, trip.state.tick)
	check("payload_config", trip.configure(850.0, 0.125), true)
	trip.command("throttle", 1.0)
	trip.advance(1.0)
	check("tank_empty", trip.state.fuel_kg, 0.0)
	check("conserved", trip.mass_kg(), 850.0)
	trip.advance(20.0)
	check("unpowered_impact", trip.state.impact_mps > 15.0, true)
	check("no_free_ascent", trip.command("ascend"), false)
	trip.advance(5000000.0)
	check("long_idle", trip.state.elapsed_s, 5000021.0)
	trip.command("rover")
	trip.command("target", 1)
	trip.command("go")
	trip.advance(1.25)
	check("motor", trip.state.drive_m > 0, true)
	check("resume_route", replay.restore(JSON.parse_string(JSON.stringify(trip.snapshot(), "", true, true))), true)
	trip.advance(25.0)
	replay.advance(25.0)
	check("route_repeat", trip.state.px, replay.state.px)
	check("terrain_crossing", trip.state.pz < -32.0 and trip.state.route == "", true)
	check("survey_away", trip.command("survey"), true)
	check("distant_sample", trip.command("sample"), true)
	check("case_mass", trip.state.sample_kg, 1.2)
	check("leave_rover", trip.command("eva"), true)
	trip.command("board")
	trip.advance(45.0)
	check("walk_home", trip.state.phase, "landed")
	check("parked_inventory", trip.site_snapshot().rovers.size(), 1)
	check("rover_mass", is_equal_approx(trip.mass_kg(), 850.0 + 1.2 - 65.0), true)
	trip.command("rover")
	trip.advance(45.0)
	check("fetch_rover", trip.state.phase, "rover")
	trip.command("board")
	trip.advance(30.0)
	check("rover_restowed", trip.state.phase, "landed")
	check("restow", trip.site_snapshot().rovers.size(), 0)
	check("mass_closes", is_equal_approx(trip.craft_mass_kg(), 851.2), true)
	var ground := trip.terrain
	for x in [-24.0, -8.0, 8.0, 24.0]:
		var gap := absf(ground.height(x - 0.00001, 4) - ground.height(x + 0.00001, 4))
		check("patch_" + str(x), gap < 0.0001, true)


func validation(save: Dictionary) -> void:
	var active := Expedition.new()
	var original := active.snapshot()
	var bad := {"tick": 1.75, "fuel_kg": -1, "spent_kg": 1000000, "phase": 42, "route": [],
		"sample_kg": 10, "target": -1, "y": NAN, "x": INF, "rover_deployed": "yes", "beacon": {"z": 0.0},
		"site": {"schema": "unknown"}, "elapsed_s": 0.0, "dry_kg": -1, "samples": {"bad": 1}}
	for field in bad:
		var candidate := save.duplicate(true)
		candidate[field] = bad[field]
		check("reject." + field, not active.restore(candidate) and original == active.state, true)
	var tampered := save.duplicate(true)
	tampered.site.taken.clear()
	check("reject.restored_deposit", active.restore(tampered), false)
	tampered = save.duplicate(true)
	tampered.site.beacons.append(null)
	check("reject.invalid_instrument", active.restore(tampered), false)
	check("reject.no_site_mutation", active.configure(800.0, 500.0, tampered.site), false)
	check("atomic", active.snapshot(), original)
	var isolated := active.snapshot()
	isolated.site.beacons.append(0)
	check("isolated", active.state.site.beacons.size(), 0)


func click(id: String) -> void:
	var b := page.get_node(id) as Button
	_clicks[id] = _clicks.get(id, 0) + 1
	check("click." + id + "." + str(_clicks[id]), b.visible and not b.disabled, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = b.get_global_rect().get_center()
		event.pressed = down
		root.push_input(event, true)


func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	root.push_input(event, true)


func camera_button(point: Vector2, id: MouseButton, twice := false, down := true) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = id
	event.position = point
	event.double_click = twice
	event.pressed = down
	root.push_input(event, true)


func camera_input() -> void:
	var original := page.view.camera.transform
	var here := Vector2(640, 381)
	camera_button(Vector2(84, 125), MOUSE_BUTTON_WHEEL_UP)
	check("ignore_sidebar", page.view.camera.transform == original, true)
	camera_button(here, MOUSE_BUTTON_WHEEL_UP)
	check("zoom", page.view.zoom < 1.0, true)
	camera_button(here, MOUSE_BUTTON_LEFT)
	var move := InputEventMouseMotion.new()
	move.position = here + Vector2(35, 18)
	move.relative = Vector2(35, 18)
	root.push_input(move, true)
	camera_button(move.position, MOUSE_BUTTON_LEFT, false, false)
	check("pan", not page.view.camera.basis.is_equal_approx(original.basis), true)
	camera_button(here, MOUSE_BUTTON_LEFT, true)
	camera_button(here, MOUSE_BUTTON_LEFT, false, false)
	check("camera_reset", page.view.camera.transform.is_equal_approx(original), true)


func capture(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("render." + tag, image.save_png("res://reports/skein-" + tag + ".png"), OK)
	var paint := 0
	var stars := 0
	for x in range(335, 964, 4):
		for y in range(90, 641, 4):
			var color := image.get_pixel(x, y)
			if color.r > 0.6 and color.g < 0.64 * color.r and color.b < 0.41 * color.r:
				paint += 1
			if color.b > 0.34 and color.b > 1.75 * color.r and y < 324:
				stars += 1
	check("visible." + tag, paint > 0 and stars > 0, true)


func pilot() -> void:
	var trip := Expedition.new()
	page = Page.new()
	page.bind_expedition(trip)
	root.add_child(page)
	# Exercise real window events with an explicit clock between player inputs.
	page.set_physics_process(false)
	page.advanced.connect(func(seconds: float): time_s += seconds)
	page.changed.connect(func(): changes += 1)
	await process_frame
	check("loaded", page.trip == trip, true)
	await capture("descent")
	camera_input()
	click("Guide")
	check("manual", trip.state.guided, false)
	key(KEY_UP, true)
	page.step(0.4)
	key(KEY_UP, false)
	check("trim", trip.state.throttle > 0.2, true)
	key(KEY_G, true)
	key(KEY_G, false)
	check("regain", trip.state.guided, true)
	click("Jump")
	check("ui_touchdown", trip.state.phase, "landed")
	await capture("landed")
	click("Eva")
	click("Survey")
	click("Sample")
	click("Beacon")
	check("ui_sample", trip.state.sample_kg, 0.8)
	check("ui_beacon", trip.site_snapshot().beacons.size(), 1)
	await capture("eva")
	var frozen := trip.snapshot()
	var path := "user://skein-test-%d.json" % OS.get_process_id()
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(frozen, "", true, true))
	file.close()
	page.hide()
	key(KEY_D, true)
	page._physics_process(3.0)
	key(KEY_D, false)
	check("focus", trip.snapshot(), frozen)
	var restored := Expedition.new()
	check("field_restore", restored.restore(JSON.parse_string(FileAccess.get_file_as_string(path))), true)
	DirAccess.remove_absolute(path)
	page.bind_expedition(restored)
	page.show()
	await process_frame
	check("resumed_beacon", page.view._beacon.visible, true)
	click("Rover")
	check("rover", restored.state.phase, "rover")
	key(KEY_W, true)
	page.step(0.75)
	key(KEY_W, false)
	check("drive", restored.state.drive_m > 0, true)
	await capture("rover")
	click("Next")
	click("Sample")
	click("Jump")
	check("outcrop", restored.state.sample_kg, 2.0)
	await capture("outcrop")
	click("Board")
	click("Jump")
	check("boarded", restored.state.phase, "landed")
	click("Ascent")
	page.step(2.0)
	await capture("ascent")
	click("Jump")
	check("returned", restored.state.phase, "departed")
	if page.has_node("Reland"):
		click("Reland")
		click("Jump")
		click("Jump")
	check("ui_reland", restored.state.phase, "landed")
	check("clock", is_equal_approx(time_s, restored.state.elapsed_s), true)
	check("notify", changes > 0, true)
	var next := Expedition.new()
	check("next_visit", next.configure(710.0, 204.0, restored.site_snapshot()), true)
	page.bind_expedition(next)
	click("Jump")
	check("visible_instrument", page.view._relics.get_child_count(), 1)
	check("removed_crystal", page.view._outcrops[0].visible, false)
	click("Eva")
	key(KEY_D, true)
	page.step(1.0)
	key(KEY_D, false)
	check("walk", next.state.walk_m > 1.0, true)
	var prior_height: float = next.state.y
	var patch := page.view.ground
	patch.update_at(Vector2(10.0, 0.0))
	for i in 32:
		if patch.is_processing():
			patch._process(1.0 / 60.0)
	check("grid_ready", patch._drawing == Vector2(16.0, 0.0), true)
	check("no_lod_impulse", next.state.y, prior_height)


func teams() -> void:
	var a := Expedition.new()
	var b := Expedition.new()
	b.state.site = a.state.site
	for party in [a, b]:
		party.advance(30.0)
		party.command("eva")
		party.command("target", 1)
		party.command("sample")
	b.advance(2.0)
	a.advance(45.0)
	var other := Expedition.new()
	check("resume_walker", other.restore(b.snapshot()), true)
	other.advance(45.0)
	check("no_second_core", other.state.sample_kg, 0.0)
	b.advance(43.0)
	check("one_core", a.state.sample_kg + b.state.sample_kg, 1.2)
	check("route_cancelled", b.state.route, "")
	check("record", b.state.site.taken.size(), 1)
	var lighter := Expedition.new()
	check("without_field_gear", lighter.configure(530.0, 300.0, {}, false, false), true)
	lighter.advance(30.0)
	check("no_spare_vehicle", lighter.command("rover"), false)
	check("still_aboard", lighter.state.phase, "landed")
	check("on_foot", lighter.command("eva"), true)
	check("no_spare_beacon", lighter.command("beacon"), false)
	check("light_save", Expedition.new().restore(lighter.snapshot()), true)

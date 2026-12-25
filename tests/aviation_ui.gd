extends SceneTree
## SIM-03 viewport input through the production cockpit and actual carrier.
const Aircraft = preload("res://core/aviation/aircraft.gd")
const Cockpit = preload("res://client/aviation/cockpit.gd")
var model := Aircraft.new()
var cockpit := Cockpit.new()
var count := 0
var failures := 0
var advanced := 0.0
var changes := 0
var requests := PackedStringArray()


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	if not ok:
		failures += 1
	count += 1
	print("CASE ", JSON.stringify({"id": "AIR-UI." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": 0.0}))


func _initialize() -> void:
	run.call_deferred()


func _request(action: String) -> void:
	requests.append(action)
	if action in ["deliver", "recover", "jettison"]:
		# The host owns the transaction. Repeating an action must not move mass twice.
		model.command(action)
		cockpit.refresh()


func _fresh() -> void:
	model = Aircraft.new()
	model.configure()
	cockpit.bind_aircraft(model)
	advanced = 0.0
	requests.clear()


func _mouse(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.pressed = down
	root.push_input(event, true)


func click(id: String, fraction := 0.5) -> void:
	var item: Control = cockpit.get_node(id)
	if not item.is_visible_in_tree() or (item is Button and item.disabled):
		check("unavailable." + id, false, true)
		return
	var rect := item.get_global_rect()
	var point := rect.position + rect.size * Vector2(fraction, 0.5)
	_mouse(point, true)
	_mouse(point, false)


func key(code: Key, down: bool, ctrl := false, letter := 0) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	event.ctrl_pressed = ctrl
	event.unicode = letter
	root.push_input(event, true)


func press(code: Key) -> void:
	key(code, true)
	key(code, false)


func enter(id: String, value: String) -> void:
	click(id)
	key(KEY_A, true, true)
	key(KEY_A, false, true)
	for ch in value:
		key(OS.find_keycode_from_string(ch), true, false, ch.unicode_at(0))
		key(OS.find_keycode_from_string(ch), false)


func jump(seconds: String) -> void:
	enter("Seconds", seconds)
	click("Jump")
	while cockpit.pending_seconds > 0.0:
		await physics_frame
	await process_frame


func capture(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("png." + tag, frame.save_png("res://reports/air-ui-" + tag + ".png"), OK)
	var sea := 0
	var instrument := 0
	for x in range(302, 936, 4):
		for y in range(90, 655, 4):
			var color := frame.get_pixel(x, y)
			sea += int(color.b > 0.45 and color.b > color.r * 1.15)
	for x in range(32, 270, 2):
		for y in range(100, 635, 2):
			instrument += int(frame.get_pixel(x, y).get_luminance() > 0.55)
	check("rendered." + tag, sea > 90 and instrument > 250, true)


func controls() -> void:
	await capture("ready")
	check("starts_paused", cockpit.paused, true)
	cockpit.set_fleet(1, 3)
	check("index", "2" in cockpit.get_node("Fleet").text and "3" in cockpit.get_node("Fleet").text, true)
	for id in ["Prev", "Next", "New", "Desk"]:
		click(id)
	check("delegated", Array(requests), ["prev", "next", "new", "desk"])
	check("unchanged", model.state.payload_kg, 500.0)
	check("camera_default", cockpit.art.mode, "chase")
	press(KEY_C)
	check("camera_key", cockpit.art.mode, "cockpit")
	click("Camera")
	check("camera_button", cockpit.art.mode, "external")
	press(KEY_C)
	click("Guide")
	check("guide", model.state.mode, "guide")
	click("Throttle", 0.8)
	check("drag_manual", model.state.mode, "manual")
	check("throttle", model.state.throttle > 0.75 and model.state.throttle < 0.85, true)
	press(KEY_Z)
	check("full", model.state.throttle, 1.0)
	press(KEY_X)
	check("cut", model.state.throttle, 0.0)
	press(KEY_B)
	check("brake", model.state.brake, 0.0)
	press(KEY_F)
	press(KEY_G)
	check("flaps", model.state.flap_setting, 1.0)
	check("gear", model.state.gear_setting, 0.0)
	press(KEY_BRACKETRIGHT)
	var trim: float = model.state.elevator
	check("nose_up_trim", trim > 0, true)
	key(KEY_W, true)
	key(KEY_D, true)
	key(KEY_Q, true)
	check("three_axes", model.state.elevator < 0 and model.state.aileron > 0 and model.state.rudder < 0, true)
	key(KEY_W, false)
	key(KEY_D, false)
	key(KEY_Q, false)
	check("trim_returns", model.state.elevator, trim)
	check("neutral_roll", model.state.aileron, 0.0)
	check("neutral_yaw", model.state.rudder, 0.0)
	click("Elevator", 0.62)
	check("mouse_trim", model.state.elevator > trim, true)
	click("Center")
	check("center", model.state.elevator, 0.0)
	click("Targets")
	enter("Height", "185.5")
	enter("Heading", "372")
	enter("Speed", "60")
	click("SetHold")
	check("easy", model.state.mode, "easy")
	check("heading", model.state.hold_heading_deg, 12.0)
	check("height", model.state.hold_height_m, 185.5)
	check("speed", model.state.hold_speed_mps, 60.0)
	enter("WindX", "-2.25")
	enter("WindY", "1.5")
	enter("WindZ", "0")
	click("SetWind")
	check("weather", model.state.wind_mps, [-2.25, 1.5, 0.0])
	await capture("targets")
	enter("Heading", "150")
	enter("Speed", "-1")
	click("SetHold")
	check("invalid_atomic", model.state.hold_heading_deg, 12.0)
	click("DeckNext")
	check("destination", model.state.destination, 2)
	click("Drills")
	click("Power")
	check("failure", model.state.engine_ok, false)
	click("Power")
	check("restart", model.state.engine_ok, true)
	check("commands_not_run", model.state.tick, 0)
	check("signals", changes > 0 and advanced == 0.0, true)
	enter("Seconds", "0.003")
	press(KEY_C)
	check("text_focus", cockpit.art.mode, "chase")
	enter("Seconds", "-3")
	click("Jump")
	check("negative_jump", cockpit.pending_seconds, 0.0)
	await jump("0.003")
	check("partial", is_equal_approx(model.state.partial_tick, 0.36), true)
	check("partial_signal", is_equal_approx(advanced, 0.003), true)
	click("Rate4")
	check("warp", cockpit.speed_scale, 4.0)
	press(KEY_SPACE)
	await physics_frame
	await physics_frame
	press(KEY_SPACE)
	check("resume", advanced > 0.003, true)
	check("space_preserves_button", cockpit.paused and cockpit.speed_scale == 4.0, true)
	check("clock", is_equal_approx(advanced, model.state.elapsed_s + model.state.partial_tick / Aircraft.HZ), true)
	enter("Seconds", "300")
	click("Jump")
	check("pending", cockpit.pending_seconds > 0.0, true)
	press(KEY_SPACE)
	check("cancel", cockpit.pending_seconds, 0.0)
	check("cancel_paused", cockpit.paused, true)
	# Guidance changed all four actuators during the resume check.
	# Establish known values before testing releases and hidden shortcuts.
	click("Controls")
	click("Center")
	press(KEY_X)
	key(KEY_A, true)
	click("Jump")
	cockpit.hide()
	var elapsed := advanced
	press(KEY_Z)
	press(KEY_SPACE)
	await physics_frame
	await physics_frame
	check("hidden_pause", cockpit.paused and cockpit.pending_seconds == 0.0, true)
	check("hidden_clock", advanced, elapsed)
	check("hidden_keyboard", model.state.throttle, 0.0)
	check("released_stick", model.state.aileron, 0.0)
	cockpit.show()


func pilot() -> void:
	_fresh()
	click("Controls")
	# The actual lift is generated by the pilot's settings, not guidance.
	press(KEY_B)
	press(KEY_Z)
	press(KEY_F)
	await jump("12.5")
	click("Elevator", 0.74)
	await jump("1.5")
	check("manual_departs", model.state.surface, "air")
	check("manual_mode", model.state.mode, "manual")
	click("Elevator", 0.55)
	# Roll from keyboard and let go over an active interval.
	key(KEY_D, true)
	click("Step")
	while cockpit.pending_seconds > 0.0:
		await physics_frame
	key(KEY_D, false)
	check("manual_roll", model.state.bank_deg > 3.0, true)
	check("roll_release", model.state.aileron, 0.0)
	check("fuel", model.state.fuel_kg < model.state.design.fuel_kg, true)
	press(KEY_H)
	check("easy_key", model.state.mode, "easy")
	press(KEY_M)
	check("manual_key", model.state.mode, "manual")
	press(KEY_L)
	check("guide_key", model.state.mode, "guide")
	click("Drills")
	click("Secure")
	check("air_rejection", model.state.secured, false)
	click("Water")
	check("water_approach", model.state.mode, "water")
	click("Glide")
	check("glide_control", model.state.mode, "glide")
	# Start an empty replenishment flight from a different island.
	var decks := Aircraft.DECKS.duplicate(true)
	decks.push_front(decks.pop_at(1))
	var second := Aircraft.new()
	second.configure({"decks": decks, "payload_kg": 0.0})
	cockpit.bind_aircraft(second)
	click("Drills")
	click("Secure")
	check("alt_home", second.state.deck_id, "shoal")
	check("replenisher", second.state.payload_kg, 0.0)
	check("tied_down", second.state.secured, true)
	# Empty host predicate keeps cooperative jumps interruptible.
	enter("Seconds", "300")
	click("Jump")
	await physics_frame
	await physics_frame
	check("no_host_skip", cockpit.pending_seconds > 0, true)
	press(KEY_SPACE)
	var reached: float = second.state.elapsed_s
	var restored := Aircraft.new()
	check("resume_snapshot", restored.restore(JSON.parse_string(JSON.stringify(second.snapshot(), "", true, true))), true)
	cockpit.bind_aircraft(restored)
	check("no_resume_jump", cockpit.paused and cockpit.pending_seconds == 0.0, true)
	check("resume_at_instant", restored.state.elapsed_s, reached)
	cockpit.can_skip = func(): return true
	# A 500-day interval with all vehicles restrained is a single dispatch.
	var before := advanced
	enter("Seconds", "43200000")
	click("Jump")
	await physics_frame
	await physics_frame
	check("long_jump", cockpit.pending_seconds, 0.0)
	check("skip_clock", restored.state.elapsed_s, reached + 43200000)
	check("skip_signal", advanced - before, 43200000.0)
	cockpit.can_skip = Callable()
	click("Secure")
	check("untied", restored.state.secured, false)
	check("previous_kept", model.state.surface, "air")


func delivery() -> void:
	_fresh()
	click("Drills")
	click("AutoSecure")
	check("auto_secure", model.state.auto_secure, true)
	click("Controls")
	click("Guide")
	await jump("23")
	check("takeoff", model.state.surface, "air")
	check("banked", absf(model.state.bank_deg) > 5.0, true)
	await capture("bank")
	await jump("120")
	click("Camera")
	check("approach", model.state.leg, "final")
	await capture("final")
	press(KEY_C)
	press(KEY_C)
	await jump("27")
	check("destination_deck", model.state.deck_id, "shoal")
	check("parked", model.state.stopped, true)
	check("secure_after_arrival", model.state.secured, true)
	check("jump_total", advanced, 170.0)
	check("jump_paused", cockpit.paused, true)
	click("Deliver")
	check("handover", Array(requests), ["deliver"])
	check("delivery", model.state.delivered_kg, 500.0)
	check("cargo", model.state.payload_kg, 0.0)
	await capture("delivery")
	click("Return")
	check("release_for_return", model.state.secured, false)
	await jump("200")
	check("home", model.state.deck_id, "cairn")
	check("return_stopped", model.state.stopped, true)
	check("home_secured", model.state.secured, true)
	check("clock_return", advanced, 370.0)


func drills() -> void:
	_fresh()
	click("Drills")
	click("Stall")
	await jump("40")
	check("stall", model.state.stall_count, 1)
	check("recovery", model.state.stalled, false)
	click("Divert")
	check("diversion", model.state.destination, 2)
	await jump("185")
	check("alternate", model.state.deck_id, "alder")
	check("alternate_stopped", model.state.stopped, true)
	_fresh()
	click("Guide")
	await jump("45")
	click("Drills")
	click("Power")
	check("engine_cut", model.state.engine_ok, false)
	check("glide", model.state.mode, "glide")
	click("Jettison")
	check("shed", model.state.lost_hardware_kg, 120.0)
	await jump("55")
	check("ditch", model.state.surface, "water")
	await capture("water")
	click("Recover")
	check("rescue", model.state.recovered_kg, 500.0)
	check("rescue_events", Array(requests), ["jettison", "recover"])
	check("no_delivery", model.state.delivered_kg, 0.0)
	check("rescue_ledger", is_equal_approx(model.state.mass_kg + model.state.burned_kg, 2380.0), true)
	click("Secure")
	check("moored", model.state.secured, true)
	click("Power")
	click("Guide")
	check("cast_off", model.state.secured, false)
	await jump("22")
	check("sea_restart", model.state.surface, "air")


func run() -> void:
	_fresh()
	root.add_child(cockpit)
	cockpit.request.connect(_request)
	cockpit.advanced.connect(func(seconds: float): advanced += seconds)
	cockpit.changed.connect(func(): changes += 1)
	await process_frame
	var phase := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args() else "aviation_ui"
	if phase in ["aviation_ui", "air_ui_controls"]:
		await controls()
	if phase in ["aviation_ui", "air_ui_pilot"]:
		await pilot()
	if phase in ["aviation_ui", "air_ui_delivery"]:
		await delivery()
	if phase in ["aviation_ui", "air_ui_drills"]:
		await drills()
	print("DONE ", count)
	quit(1 if failures or count == 0 else 0)

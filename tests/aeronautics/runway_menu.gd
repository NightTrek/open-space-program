extends "res://tests/drafting_ui.gd"
## Fresh rollouts through the real Sandbox, Runway controls and shared clock.
const AIR := "Range/Aircraft/"
const Runway = preload("res://client/aeronautics/view.gd")
var page
var deck


func _open(design: String) -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://runway-menu-" + design + ".json"
	root.add_child(app)
	await process_frame
	if design == "Swift":
		await click("Workshop/Horizontal")
	await click("Workshop/Fly")
	line = app.session.line
	deck = app.panels.Range
	var before: Dictionary = line.snapshot().duplicate(true)
	if design == "Swift":
		await press(KEY_R)
	else:
		await click("Range/Power/Runway")
	page = app.get_node(AIR)
	var tag := "runway_" + design.to_lower()
	var r: Dictionary = page.reading
	check(tag + ".start", [r.name, r.lit, r.active, line.clock_s, deck.rate], [design, false, false, 0.0, 0.0])
	await capture(tag)
	var visible := []
	for id in ["Equilibrium", "Incidence0", "PitchParts", "RollParts", "YawParts", "Forces", "Flow"]:
		if page.find_child(id, true, false).is_visible_in_tree():
			visible.append(id)
	check(tag + ".quiet", visible, [])
	var toggle: Button = page.get_node_or_null("Telemetry/Details")
	check(tag + ".disclosure", toggle != null and toggle.is_visible_in_tree() and not toggle.disabled, true)
	check(tag + ".warning", page.get_node("Hint").text, "No engine lit. Stage explicitly for powered flight.")
	check(tag + ".unchanged", line.snapshot() == before and not deck.busy(), true)


func _settings() -> Array:
	var draft := []
	for id in page.FIELDS:
		draft.append(page.get_node(id).text)
	return draft


func _state() -> Array:
	return [line.snapshot(), line.control_owner(), line.aircraft().snapshot(), deck.rate, deck.busy(),
		_settings(), page.get_node("Interval").text, page.selected, page.reading].duplicate(true)


func _fits(tag: String) -> void:
	var problems := []
	var visible := []
	var bounds: Rect2 = page.get_node("Telemetry").get_global_rect()
	for item in page.get_node("Telemetry").find_children("*","Control",true,false):
		if not item.is_visible_in_tree() or not (item is Label or item is Button):
			continue
		var rect: Rect2 = item.get_global_rect()
		var ink: Vector2 = item.get_theme_font("font").get_string_size(item.text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, item.get_theme_font_size("font_size"))
		if not bounds.encloses(rect) or ink.x > rect.size.x or ink.y > rect.size.y:
			problems.append([item.text, str(rect), str(ink)])
		for other in visible:
			if rect.intersects(other.get_global_rect()):
				problems.append([item.text, other.text])
		visible.append(item)
	check("runway." + tag + ".fit", problems, [])


func _selected(id: String, keys: Array) -> bool:
	for key in keys:
		var button: Button = page.get_node(key)
		var face := button.get_theme_stylebox("normal") as StyleBoxFlat
		if not face or (face.border_width_bottom >= 2) != (key == id) or \
				button.accessibility_name.contains("selected") != (key == id):
			return false
	return true


func _text(key: String) -> String:
	var value: Label = page.get_node("Telemetry").find_child(key,true,false)
	return value.text if value and value.is_visible_in_tree() else "(hidden)"


func _moments(reading: Dictionary) -> bool:
	for i in 3:
		var axis: String = ["Pitch","Roll","Yaw"][i]
		for end in ["Min","Max"]:
			var nm: float = reading.authority["negative_nm" if end == "Min" else "positive_nm"][i]
			var text := _text(axis + end)
			if absf(nm) < 0.5:
				if text != "0":
					return false
				continue
			var scale := 1e6 if absf(nm) >= 1e6 else (1e3 if absf(nm) >= 1e3 else 1.0)
			var expected := "%+.0f" % nm if scale == 1.0 else "%+.1f" % (nm/scale) + (" M" if scale == 1e6 else " k")
			if text != expected:
				return false
	return true


func _swift() -> void:
	var toggle: Button = page.get_node("Telemetry/Details")
	var modes := ["Circuit","Cruise","Approach"]
	var views := ["Horizon","Pattern"]
	check("runway.swift.cues", [_text("EngineState"), _text("TrueSpeed"), _text("CueSupport"), _text("CueRotate")],
		["Not lit","0.0 m/s","28.7 m/s","43.0 m/s"])
	check("runway.swift.area", _text("NoWing"), "(hidden)")
	check("runway.swift.settings", _settings(), ["150","65","90","32","48","3.2"])
	check("runway.swift.choice", _selected("Circuit",modes) and _selected("Horizon",views), true)
	check("runway.swift.actions", [page.get_node("Stage").text, page.get_node("Engage").text],
		["Activate stage 0", "Engage circuit"])
	_fits("swift")
	var paused := _state()
	await click(AIR + "Pattern")
	check("runway.plan", _selected("Pattern",views) and page.get_node("Route").visible, true)
	await press(KEY_TAB)
	check("runway.keyboard", toggle.has_focus() and toggle.text.contains("Details"), true)
	await press(KEY_ENTER)
	check("runway.open", toggle.has_focus() and toggle.text.contains("Summary")
		and _text("Equilibrium") == "Unpowered" and _text("TrueSpeed") == "(hidden)", true)
	_fits("detail")
	await press(KEY_ENTER)
	check("runway.closed", toggle.has_focus() and _text("CueRotate") == "43.0 m/s", true)
	await click(AIR + "Horizon")
	check("runway.pure", _state() == paused, true)
	await click(AIR + "Cruise")
	await text_in(AIR + "Heading","135")
	await text_in(AIR + "Bank","-28")
	await text_in(AIR + "Airspeed","bad")
	check("runway.cruise", _selected("Cruise",modes) and page.get_node("Heading").editable, true)
	await click(AIR + "Approach")
	check("runway.approach", _selected("Approach",modes) and not page.get_node("Heading").editable, true)
	var invalid := _state()
	await click(AIR + "Telemetry/Details")
	check("runway.invalid", _state() == invalid and page.get_node("Hint").text.contains("Enter finite")
		and page.get_node("Airspeed").text == "bad" and toggle.has_focus(), true)
	await capture("runway_draft")
	await click(AIR + "Engage")
	await click(AIR + "Telemetry/Details")
	check("runway.still", _state() == invalid and line.clock_s == 0.0, true)
	await text_in(AIR + "Airspeed","65")
	await click(AIR + "Circuit")
	check("runway.bearing", page.get_node("Direction").text.contains("090°")
		and page.get_node("Direction").text.contains("− left") and page.reading.trial.bank_deg == -28, true)
	await click(AIR + "Engage")
	check("runway.no_ignition", [line.control_owner(),page.reading.lit,line.active().state.stage],["aircraft",false,0])
	await click(AIR + "Stage")
	check("runway.explicit", [line.control_owner(),page.reading.lit,line.clock_s],["manual",true,0.0])
	await click(AIR + "Engage")
	check("runway.handoff", [line.control_owner(),page.reading.status,page.get_node("Draft").text],
		["aircraft","Launch roll","ACTIVE"])
	await click(AIR + "Pattern")
	check("runway.left", page.get_node("Route")._side, -1.0)
	await click(AIR + "Telemetry/Details")
	await text_in(AIR + "Interval","12")
	await click(AIR + "Advance")
	while deck.busy():
		await process_frame
	await process_frame
	var r: Dictionary = page.reading
	check("runway.climb", [line.clock_s,r.status,r.active], [12.0,"Climb",true])
	check("runway.trim", [_text("Incidence0"),_text("Elevator1"),_text("Throttle2")],
		["%+.1f°" % r.alpha_deg,"%+.0f%%" % (100*r.trim.pitch),"%.0f%%" % (100*r.approach_trim.throttle)])
	check("runway.forces", [_text("Pressure"),_text("Flow"),_text("Wing")],
		["%.3f kPa" % (r.dynamic_pressure_pa / 1000),"%.3f kg/s" % r.flow_kg_s,"%.1f m² wing" % r.wing.area_m2])
	check("runway.authority", _text("PitchParts") == "2 surfaces" and _text("PitchMin") != "0"
		and _text("PitchMax") != "0" and _text("YawParts") == "1 surface" and _moments(r), true)
	_fits("climb")
	await capture("runway_details")
	var flying := _state()
	await click(AIR + "Telemetry/Details")
	await click(AIR + "Horizon")
	check("runway.readings", [_text("TrueSpeed"),_text("CueSupport"),_text("CueRotate")],
		["%.1f m/s" % r.airspeed_mps, "%.1f m/s" % r.wing_speed_mps, "%.1f m/s" % r.rotation_mps])
	check("runway.flight_pure", _state() == flying and page.get_node("Director").visible, true)
	await capture("runway_climb")
	await click(AIR + "Play")
	await click(AIR + "Telemetry/Details")
	var running := _state()
	# Enter down and up in one frame. Any intervening display tick would legitimately move the aircraft.
	for down in [true,false]:
		var event := InputEventKey.new()
		event.pressed = down
		event.keycode = KEY_ENTER
		root.push_input(event,true)
	check("runway.live", deck.rate > 0 and line.clock_s > 12.0 and toggle.has_focus()
		and toggle.text.contains("Details") and _state() == running, true)
	check("runway.live.area", _text("NoWing"), "(hidden)")
	await click(AIR + "Play")
	await click(AIR + "Cancel")
	check("runway.manual", [line.control_owner(),deck.rate,page.get_node("Cancel").disabled], ["manual",0.0,true])
	await press(KEY_R)
	check("runway.return", not page.is_visible_in_tree() and deck.sky.visible, true)


func _spire() -> void:
	var before := _state()
	var warnings: Array = page.reading.warnings
	check("runway.spire.no_wing", [_text("EngineState"),_text("CueSupport"),_text("CueRotate")],["Not lit","—","—"])
	check("runway.spire.area", _text("NoWing"), "No horizontal lifting area")
	_fits("spire")
	check("runway.spire.notes", warnings.size(), 6)
	var seen := []
	for i in warnings.size():
		seen.append(page.get_node("Hint").text)
		await click(AIR + "NextNote")
	check("runway.spire.all", seen, warnings)
	check("runway.spire.wrap", page.get_node("Hint").text == warnings[0] and page.get_node("NextNote").has_focus(), true)
	await click(AIR + "Telemetry/Details")
	check("runway.spire.details", [_text("PitchParts"),_text("Wing"),_text("RotateAt")],["0 surfaces","0.0 m² wing","—"])
	check("runway.spire.clear", _text("NoWing"), "(hidden)")
	await click(AIR + "Telemetry/Details")
	check("runway.spire.pure", _state() == before, true)


func _switches(swift: Line.Craft, pilot: Runway.Pilot) -> void:
	# Reuse the same instrument. Zero density and zero wing area both remove the speed cues.
	var orbital := Line.Craft.new()
	var rocket := Line.Craft.new()
	var coast := {"position_m": [0.0, Line.Craft.O.Flight.RADIUS + 100000.0, 0.0], "velocity_mps": [0.0, 0.0, -2420.0]}
	check("runway.switch.fixtures", orbital.configure(store.bench.resolved(), coast)
		and store.example("spire") and rocket.configure(store.bench.resolved()), true)
	page.present(rocket, pilot)
	check("runway.switch.rocket", [page.reading.wing.area_m2, _text("NoWing")], [0.0, "No horizontal lifting area"])
	page.present(orbital, pilot)
	check("runway.switch.vacuum", [page.reading.wing.area_m2 > 0, page.reading.density_kg_m3,
		_text("CueSupport"), _text("CueRotate"), _text("NoWing")], [true, 0.0, "—", "—", "(hidden)"])
	page.present(swift, pilot)
	check("runway.switch.back", _text("NoWing") == "(hidden)"
		and _text("CueRotate") == "%.1f m/s" % page.reading.rotation_mps, true)


func _wide() -> void:
	# One isolated, high-speed force sample, using the real solver and instrument.
	# The ordinary sandbox rollouts above do not start with this velocity.
	var craft := Line.Craft.new()
	var pilot := Runway.Pilot.new()
	var initial := {"hz":60, "position_m":[0.0, Line.Craft.O.Flight.RADIUS + 1000.0, 0.0],
		"velocity_mps":[0.0, -240.0, -2450.0]}
	check("runway.fast.swift", store.example("swift") and craft.configure(store.bench.resolved(), initial), true)
	check("runway.fast.step", craft.advance(1.0 / 60), true)
	var before := craft.snapshot()
	page = Runway.new()
	app = page
	root.add_child(page)
	page.present(craft,pilot)
	await process_frame
	await click("Telemetry/Details")
	var r: Dictionary = page.reading
	check("runway.fast.forces", _text("Forces"), "%.2f / %.2f kN" % [r.lift_n / 1000, r.drag_n / 1000])
	_fits("fast")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image().get_region(Rect2i(page.get_global_rect()))
		check("render.runway_fast", frame.save_png("res://reports/runway_fast.png"), OK)
	await press(KEY_TAB)
	check("runway.fast.next", page.get_node("Play").has_focus(), true)
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = KEY_TAB
		event.shift_pressed = true
		event.pressed = down
		root.push_input(event,true)
	check("runway.fast.previous", page.get_node("Telemetry/Details").has_focus(), true)
	page.present(craft,pilot,false,"",{"lat_rad":0.0,"lon_rad":0.0,"azimuth_rad":INF})
	check("runway.fast.unavailable", root.gui_get_focus_owner() == null and page.reading.is_empty()
		and not page.get_node("Telemetry/Details").is_visible_in_tree() and page.get_node("Engage").disabled, true)
	page.present(craft,pilot)
	check("runway.fast.restored", page.get_node("Telemetry/Details").is_visible_in_tree()
		and page.reading == r and craft.snapshot() == before and not pilot.active(), true)
	_switches(craft, pilot)
	page.queue_free()
	await process_frame


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	await _wide()
	for design in ["Swift", "Spire"]:
		await _open(design)
		if design == "Swift":
			await _swift()
		else:
			await _spire()
		app.queue_free()
		await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)

extends "res://tests/aeronautics/instrument.gd"
## Fly the same Swift from two rotating strips through real controls.
const Strip = preload("res://tests/aeronautics/runway_bearing.gd")
const Runway = Pilot.AirData.Runway
var pad := {}


func _sync(message := "") -> void:
	page.present(aircraft, pilot, playing, message, pad)


func _command(action: String, args: Dictionary) -> void:
	if action != "engage":
		super(action, args)
		return
	actions.append([action, args.duplicate(true)])
	var ok := pilot.engage(aircraft, args.mode, args.options, pad)
	_sync("" if ok else pilot.reason)


func _rollout(tag: String, position: Dictionary) -> void:
	pad = position
	var library := Library.new()
	check(tag + ".design", library.example("swift"), true)
	aircraft = Craft.new()
	pilot = Pilot.new()
	check(tag + ".pose", aircraft.configure_on_surface(library.bench.resolved(), Strip.environment(),
		Strip.EPOCH, pad.lat_rad, pad.lon_rad, pad.azimuth_rad), true)
	aircraft.reference = Strip.Reference.new(Strip.EPOCH)


func _aligned(tag: String) -> void:
	var s := aircraft.state
	var epoch: float = Strip.EPOCH + s.tick / float(s.hz)
	var axes := Strip.Pad.frame(s.environment, epoch, pad.lat_rad, pad.lon_rad, pad.azimuth_rad)
	var back := F.conjugate(s.attitude_q)
	var display = control("Director")
	var side: Vector3 = display._surface.get_shader_parameter("right_axis")
	var axis: Vector3 = display._surface.get_shader_parameter("along_axis")
	check(tag + ".level", side.is_equal_approx(F.vector(F.rotate(back, axes.right))), true)
	check(tag + ".heading", axis.is_equal_approx(F.vector(F.rotate(back, axes.forward))), true)
	var at: Vector2 = display._surface.get_shader_parameter("position_m")
	check(tag + ".position", at.is_equal_approx(Vector2(page.reading.cross_m, page.reading.along_m)), true)


func _exercise() -> void:
	_rollout("first", Strip.location(41.6, 179.987, 37.0))
	var parent := Keyboard.new()
	root.add_child(parent)
	page = load(DISPLAY).new()
	page.position = Vector2(0, 76)
	parent.instrument = page
	page.command_requested.connect(_command)
	page.play_requested.connect(_play)
	_sync()
	parent.add_child(page)
	await process_frame
	var site := Runway.from_pad(aircraft.state.environment, pad)
	var before := aircraft.snapshot()
	check("location.initial", page.reading.options.runway == site, true)
	check("location.strip", control("Direction").text.contains("037°"), true)
	check("location.heading", control("Nose").text.contains("037°"), true)
	check("location.still", control("Track").text.contains("—"), true)
	check("location.course", control("Heading").text.to_float(), 37.0)
	check("location.fixed", control("Heading").editable, false)
	_aligned("display")
	await capture("bearing")
	click("Cruise")
	check("cruise.edit", control("Heading").editable, true)
	enter("Heading", "303.125")
	await process_frame
	check("cruise.trial", page.reading.trial.heading_deg, 303.125)
	check("cruise.read_only", aircraft.snapshot() == before and not actions, true)
	click("Stage")
	check("cruise.keep", control("Heading").text, "303.125")
	click("Engage")
	check("cruise.mode", pilot.mode, "cruise")
	check("cruise.command", pilot.snapshot().options.heading_deg, 303.125)
	check("cruise.target", pilot.snapshot().options.runway == site, true)
	click("Pattern")
	check("cruise.pattern", control("Route").visible and control("Route")._r.trial.runway == site, true)
	click("Horizon")
	click("Cancel")
	check("cruise.release", pilot.active(), false)
	check("cruise.strip", page.reading.options.runway == site, true)
	pad.azimuth_rad = INF
	check("invalid.owned", page.reading.options.runway == site, true)
	_sync()
	check("invalid.cleared", page.reading.is_empty(), true)
	check("invalid.strip", control("Director").visible or control("Route").visible, false)
	check("invalid.block", control("Engage").disabled, true)
	click("Pattern")
	check("invalid.pattern", control("Route").visible, false)
	click("Play")
	check("invalid.play", playing and control("Play").text.contains("Pause"), true)
	click("Play")
	_rollout("second", Strip.location(-56.0, -144.25, 271.123456789))
	var target := pad.duplicate(true)
	pad.azimuth_rad = INF
	_sync()
	check("invalid.stage", control("Stage").text, "Activate stage 0")
	pad = target
	_sync()
	check("bearing.ready", control("Director").visible and control("Telemetry").visible, true)
	check("bearing.west", control("Direction").text.contains("271°"), true)
	var selected: float = page.reading.options.heading_deg
	click("Stage")
	click("Engage")
	check("bearing.frozen", pilot.snapshot().options.heading_deg, selected)
	check("bearing.live", control("Draft").text, "ACTIVE")
	check("bearing.rise", pilot.advance(aircraft, 12.00390625), true)
	playing = true
	_sync()
	check("bearing.phase", pilot.status, "Climb")
	check("bearing.positive", page.reading.pitch_deg > 0.0, true)
	check("bearing.course", control("Track").text.contains("271°"), true)
	check("bearing.fraction", aircraft.state.partial_tick > 0.0, true)
	check("bearing.mode", control("TimeMode").text, "Running")
	_aligned("rise")
	await capture("bearing_climb")
	pilot.cancel(aircraft)
	page.present(aircraft, null, false, "", pad)
	check("bearing.detached", control("Engage").disabled, true)
	check("bearing.retained", page.reading.runway_deg, selected)
	# A saved approach can target the historical equatorial strip even
	# when the aircraft launched elsewhere. Reapplying must preserve it.
	check("legacy.target", pilot.engage(aircraft, "approach", {"runway": Runway.DEFAULT}, pad), true)
	_sync()
	check("legacy.preview", page.reading.options.runway == Runway.DEFAULT, true)
	click("Engage")
	check("legacy.applied", pilot.snapshot().options.runway == Runway.DEFAULT, true)
	parent.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)

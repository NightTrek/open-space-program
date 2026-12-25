extends Control
const UI = preload("res://client/program/palette.gd")

signal rate_changed(rate: float)
signal jump(seconds: float)
signal command(id: String, value: float)
signal navigate(id: String)

var readouts := {}
var fields := {}
var s := {}
var jump_seconds := 500.0
var throttle := ColorRect.new()
var rate := 1.0
var previous_mode := ""
var last_ship := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.panel(self, Rect2(22, 94, 252, 555))
	UI.panel(self, Rect2(956, 94, 302, 555))
	UI.panel(self, Rect2(22, 665, 1236, 112))
	readouts.title = UI.text(self, Rect2(42, 106, 215, 42), "", 24)
	readouts.phase = UI.text(self, Rect2(42, 150, 216, 26), "", 15, UI.SEA)
	var rows := [["alt", "Altitude"], ["speed", "Speed"], ["climb", "Vertical"],
		["ap", "Apoapsis"], ["pe", "Periapsis"], ["fuel", "Propellant"], ["q", "Pressure"]]
	for i in rows.size():
		var y := 205 + i * 49
		UI.text(self, Rect2(42, y, 92, 26), rows[i][1], 15, UI.SUB)
		readouts[rows[i][0]] = UI.text(self, Rect2(126, y - 2, 130, 30), "", 16, UI.TEXT, true)
	readouts.stage = UI.text(self, Rect2(42, 551, 214, 30), "", 15, UI.SUN)
	readouts.mass = UI.text(self, Rect2(42, 592, 214, 30), "", 17)
	readouts.control = UI.text(self, Rect2(974, 110, 269, 32), "", 17, UI.SEA)
	readouts.power = UI.text(self, Rect2(976, 154, 262, 28), "", 16)
	var track := ColorRect.new()
	track.color = UI.EDGE
	track.position = Vector2(976, 189)
	track.size = Vector2(260, 8)
	add_child(track)
	throttle.color = UI.SEA
	track.add_child(throttle)
	for item in [
		["ThrottleDown", "− 10%", 0, 0], ["ThrottleUp", "+ 10%", 1, 0],
		["PitchDown", "Pitch  −5°", 0, 1], ["PitchUp", "Pitch  +5°", 1, 1],
		["Manual", "Manual", 0, 2], ["Guide", "Guidance", 1, 2],
		["Coast", "Cut thrust", 0, 3], ["Retro", "Retrograde", 1, 3],
		["Stage", "Stage", 0, 4], ["Canopy", "Chute", 1, 4],
		["Abort", "Abort", 0, 5], ["Return", "Return", 1, 5]]:
		var b := UI.button(self, item[0], Rect2(974 + item[2] * 136, 214 + item[3] * 53, 126, 43), item[1], act.bind(item[0]))
		fields[item[0]] = b
	UI.paint(fields.Abort, Color("492a26"), UI.RED)
	UI.paint(fields.Return, UI.SEA, UI.DARK)
	UI.text(self, Rect2(976, 540, 258, 24), "Target altitude  /  km", 15, UI.SUB)
	var entry := LineEdit.new()
	entry.name = "Target"
	entry.position = Vector2(975, 575)
	entry.size = Vector2(145, 44)
	entry.text = "150"
	entry.alignment = HORIZONTAL_ALIGNMENT_CENTER
	entry.add_theme_stylebox_override("normal", UI.box(UI.DARK))
	entry.text_submitted.connect(func(_value: String): act("Target"))
	add_child(entry)
	fields.Target = UI.button(self, "ApplyTarget", Rect2(1130, 575, 111, 44), "Set target", act.bind("Target"))
	readouts.clock = UI.text(self, Rect2(43, 677, 248, 32), "", 18, UI.SEA)
	UI.button(self, "Separation", Rect2(316, 674, 255, 36), "Staging and recovery", navigate.emit.bind("Separation"), false, 16)
	readouts.info = UI.text(self, Rect2(42, 717, 548, 40), "", 18)
	UI.text(self, Rect2(593, 678, 429, 29), "Simulation rate      •      Space to pause", 15, UI.SUB)
	UI.button(self, "Pause", Rect2(592, 715, 86, 43), "Pause", toggle_pause)
	for i in 3:
		var factor: int = [1, 10, 100][i]
		UI.button(self, "Rate%d" % factor, Rect2(690 + 90 * i, 715, 79, 43), "%d×" % factor, rate_changed.emit.bind(float(factor)))
	UI.button(self, "Jump", Rect2(963, 715, 270, 43), "", jump_to, true)
	UI.text(self, Rect2(963, 678, 290, 28), "Advance simulation time", 15, UI.SUB)


func act(id: String) -> void:
	if s.is_empty() or (fields.has(id) and fields[id].disabled):
		return
	match id:
		"ThrottleDown", "ThrottleUp":
			command.emit("throttle", clampf(s.throttle + (0.1 if id == "ThrottleUp" else -0.1), 0.0, 1.0))
		"PitchDown", "PitchUp":
			command.emit("pitch", s.pitch_deg + (5.0 if id == "PitchUp" else -5.0))
		"Canopy":
			command.emit("cut" if s.parachute else "parachute", 0.0)
		"Retro":
			command.emit("retrograde", 0.0)
		"Target":
			$Target.release_focus()
			if $Target.text.is_valid_float():
				command.emit("target", $Target.text.to_float() * 1000)
			$Target.text = str(s.target_altitude_m / 1000.0)
		_:
			command.emit(id.to_lower(), 0.0)


func jump_to() -> void:
	if s.phase in ["landed", "crashed"]:
		navigate.emit("Yard")
	else:
		jump.emit(jump_seconds)


func toggle_pause() -> void:
	rate_changed.emit(0.0 if rate > 0 else 1.0)


func _input(event: InputEvent) -> void:
	# A focused button would also interpret Space as a second activation.
	if not is_visible_in_tree() or $Target.has_focus():
		return
	if event is InputEventKey and event.keycode == KEY_SPACE:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo:
			toggle_pause()


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.pressed or event.echo or $Target.has_focus():
		return
	match event.keycode:
		KEY_W: act("ThrottleUp")
		KEY_S: act("ThrottleDown")
		KEY_A: act("PitchDown")
		KEY_D: act("PitchUp")
		KEY_X: act("Coast")
		KEY_G: act("Guide")
		KEY_M: navigate.emit("Map")
		_: return
	get_viewport().set_input_as_handled()


func present(world, speed: float) -> void:
	s = world.active().state
	rate = speed
	var done: bool = s.phase in ["landed", "crashed"]
	readouts.title.text = world.design().name
	readouts.phase.text = "FLIGHT %02d    /    %s" % [world.selected + 1, s.phase.to_upper()]
	readouts.alt.text = UI.distance(s.altitude_m)
	readouts.speed.text = "%.1f m/s" % s.speed_mps
	readouts.climb.text = "%+.1f m/s" % s.vertical_mps
	readouts.ap.text = "—" if done else UI.distance(s.apoapsis_m) if s.bound else "Escape"
	readouts.pe.text = "—" if done else UI.distance(s.periapsis_m)
	readouts.fuel.text = "%.1f kg" % maxf(s.fuel_kg, 0)
	readouts.q.text = "%.1f kPa" % (s.dynamic_pressure_pa / 1000.0)
	readouts.mass.text = "%.0f kg   /   %.2f TWR" % [s.mass_kg, s.twr]
	readouts.stage.text = "POD RELEASED" if s.stage >= s.design.stages.size() else "STAGE  %d  /  %d" % [s.stage + 1, s.design.stages.size()]
	readouts.control.text = "TOUCHDOWN" if done else s.mode.to_upper() + "   /   CONTROL"
	readouts.power.text = "Power  %d%%         Pitch  %.1f°" % [roundi(100 * s.throttle), s.pitch_deg]
	throttle.size = Vector2(260.0 * s.throttle, 8.0)
	readouts.clock.text = "T+ " + UI.clock(s.elapsed_s) + ("     Paused" if rate == 0 else "     %.0f×" % rate)
	readouts.info.text = str(s.advisory) + ("  •  %.1f m/s" % s.impact_mps if done else "")
	if world.queue().pending():
		var queue = world.queue()
		var control := "Cutoff" if queue.active else "Ignition"
		readouts.info.text = "Armed   •   %s in %.2f s   •   Map for plan" % [control, queue.next_offset_s(world.active())]
	$Pause.text = "Pause" if speed > 0 else "Play"
	fields.Guide.text = "Launch" if s.phase == "pad" and not s.guided else "Guidance"
	fields.Canopy.text = "Cut chute" if s.parachute else "Arm chute"
	jump_seconds = 4000.0 if s.mode in ["return", "recover"] else 500.0
	$Jump.text = "Return to shipyard" if done else "+ %d seconds   →" % jump_seconds
	if last_ship != world.selected or previous_mode != s.phase:
		for b in fields.values():
			b.disabled = done and s.stage == s.design.stages.size()
		last_ship = world.selected
		previous_mode = s.phase
		if not $Target.has_focus():
			$Target.text = str(s.target_altitude_m / 1000.0)
	fields.Stage.disabled = s.stage == s.design.stages.size()

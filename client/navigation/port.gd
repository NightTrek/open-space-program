extends Control
## The instruments use port-relative motion. Inertial matching alone leaves
## a radial drift as the station rotates through its orbit.
const Station = preload("res://client/station/view.gd")
const UI = preload("res://client/program/palette.gd")

signal navigate(page: String)
signal message(text: String)
signal jump(seconds: float)
signal rate_changed(rate: float)

var fleet
var rate := 0.0
var f: Dictionary = {}
var rows := {}
var mode: Label
var notes: Label
var identity: Label
var time: Label
var fuel: Label
var camera: Control
var action_buttons := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.panel(self, Rect2(22, 94, 265, 553))
	UI.panel(self, Rect2(953, 94, 305, 553))
	UI.panel(self, Rect2(22, 665, 1236, 112))
	UI.text(self, Rect2(43, 109, 211, 31), "PORT APPROACH", 15, UI.SEA)
	identity = UI.text(self, Rect2(42, 149, 222, 42), "", 23)
	var data := [["gap", "Port gap"], ["cross", "Offset"], ["closing", "Closing"],
		["drift", "Drift"], ["brake", "Brake in"], ["axis", "Alignment"], ["dwell", "Capture"]]
	for i in data.size():
		var y := 213 + i * 49
		UI.text(self, Rect2(42, y, 101, 28), data[i][1], 16, UI.SUB)
		rows[data[i][0]] = UI.text(self, Rect2(144, y, 121, 28), "", 16, UI.TEXT, true)
	fuel = UI.text(self, Rect2(42, 580, 228, 33), "", 16, UI.SUN)
	mode = UI.text(self, Rect2(973, 112, 262, 30), "", 18, UI.SEA)
	UI.text(self, Rect2(973, 153, 262, 28), "Translation control", 16, UI.SUB)
	for spec in [["In", "Close", 0, 0], ["Out", "Back out", 1, 0],
		["Up", "Radial  +", 0, 1], ["Down", "Radial  −", 1, 1],
		["Brake", "Brake", 0, 2], ["Coast", "Coast", 1, 2],
		["Guide", "Guidance", 0, 3], ["Abort", "Retreat", 1, 3]]:
		var rect := Rect2(973 + spec[2] * 137, 193 + spec[3] * 56, 127, 44)
		action_buttons[spec[0]] = UI.button(self, spec[0], rect, spec[1], act.bind(spec[0].to_lower()))
	UI.paint(action_buttons.Abort, Color("492a26"), UI.RED)
	UI.button(self, "Undock", Rect2(973, 430, 264, 46), "Undock", act.bind("undock"))
	UI.button(self, "Free", Rect2(973, 489, 264, 46), "Leave approach", act.bind("cancel"))
	UI.button(self, "Trade", Rect2(973, 563, 264, 50), "Exchange   →", navigate.emit.bind("Trade"), true)
	time = UI.text(self, Rect2(43, 676, 434, 35), "", 18, UI.SEA)
	notes = UI.text(self, Rect2(43, 717, 541, 38), "", 17)
	UI.text(self, Rect2(579, 678, 430, 30), "Time step   /   holds current input", 15, UI.SUB)
	UI.button(self, "Pause", Rect2(578, 715, 95, 43), "Play", toggle)
	for i in 3:
		var step: int = [1, 10, 60][i]
		UI.button(self, "Step%d" % step, Rect2(686 + i * 102, 715, 90, 43), "+ %d s" % step, jump.emit.bind(float(step)))
	UI.button(self, "Jump", Rect2(996, 715, 235, 43), "+ 600 seconds   →", jump.emit.bind(600.0), true)


func toggle() -> void:
	rate_changed.emit(0.0 if rate > 0 else 1.0)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey:
		return
	if event.keycode == KEY_SPACE:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo:
			toggle()


func act(id: String) -> void:
	if not fleet.proximity_command(id):
		message.emit(fleet.notice)
		return
	if not fleet.pair().active:
		rate_changed.emit(0.0)
		navigate.emit("Flight")
		return
	present(fleet, rate)


func present(world, speed: float) -> void:
	fleet = world
	rate = speed
	if not fleet.pair().active:
		return
	f = fleet.pair().state
	identity.text = fleet.target_name()
	mode.text = ("DOCKED" if f.locked else str(f.mode).to_upper()) + "    /    PORT"
	rows.gap.text = UI.distance(f.range_m)
	rows.cross.text = "%+.3f m" % f.lateral_m
	rows.closing.text = "%+.3f m/s" % f.closing_mps
	rows.drift.text = "%+.3f m/s" % f.lateral_mps
	rows.brake.text = UI.distance(f.stop_m) if f.stop_m >= 0 else "—"
	rows.axis.text = "%+.2f°" % f.axis_error_deg
	rows.dwell.text = "Locked" if f.locked else "%.3f s" % f.dwell_s
	fuel.text = "RCS used    %.3f kg" % f.fuel_kg
	for id in action_buttons:
		action_buttons[id].disabled = f.locked or (f.mode == "capture" and id != "Abort")
	$Undock.disabled = not f.locked
	$Free.disabled = f.locked
	$Pause.text = "Pause" if rate > 0 else "Play"
	time.text = "T+ " + UI.clock(fleet.clock_s) + ("     Paused" if rate == 0 else "     %.0f×" % rate)
	notes.text = f.advisory
	if not camera:
		camera = Station.new()
		camera.name = "Station"
		add_child(camera)
		move_child(camera, 0)
	camera.present(f, fleet.active().state, fleet.target().state)

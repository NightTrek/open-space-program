extends Control
## Self-stepping only while visible. The campaign owns time outside this panel.
signal advanced(seconds: float)
signal changed

const UI = preload("res://client/program/palette.gd")
const Expedition = preload("res://core/surface/expedition.gd")
const View = preload("res://client/surface/view.gd")
const Scope = preload("res://client/surface/scope.gd")
const CLEAR := Rect2(278, 72, 722, 571)
const PHASES := {"descent": "Final descent", "landed": "Landed", "eva": "On foot",
	"rover": "Rover", "ascent": "Ascent", "departed": "Ascent complete"}
const ACTIONS := {
	"Run": "Resume", "Jump": "+ 30 seconds", "Guide": "Manual", "Cut": "Cut thrust",
	"Less": "− Thrust", "More": "+ Thrust", "Eva": "Step outside", "Rover": "Drive rover",
	"Beacon": "Deploy beacon", "Sample": "Collect core", "Go": "Go to site",
	"Survey": "Survey", "Board": "Board lander", "Ascent": "Lift off", "Next": "Next site", "Reland": "Turn back and land",
}
var trip := Expedition.new()
# Optional campaign driver resolves simultaneous traverses on the same clock.
var pilot := Callable()
var view: View
var running := false
var _buttons := {}
var _rows := []
var _scope := Scope.new()
var _heading: Label
var _topline: Label
var _message: Label
var _help: Label
var _sample: Label
var _site: Label
var _scale: Label
var _fuel: ColorRect
var _keys := {}
var _drag := false
var _note := ""


func _ready() -> void:
	size = Vector2(1280, 800)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.panel(self, Rect2(18, 92, 250, 329))
	UI.text(self, Rect2(35, 101, 218, 26), "SKEIN   /   BRINE CUT", 14, UI.SEA)
	_heading = UI.text(self, Rect2(34, 128, 226, 36), "", 24)
	for i in 8:
		_rows.append([UI.text(self, Rect2(35, 169 + 27 * i, 113, 24), "", 15, UI.SUB),
			UI.text(self, Rect2(147, 169 + 27 * i, 103, 24), "", 15, UI.TEXT, true)])
	var rail := ColorRect.new()
	rail.position = Vector2(35, 395)
	rail.size = Vector2(214, 5)
	rail.color = UI.EDGE
	add_child(rail)
	_fuel = ColorRect.new()
	_fuel.color = UI.SEA
	rail.add_child(_fuel)
	UI.panel(self, Rect2(1014, 92, 248, 348))
	UI.text(self, Rect2(1032, 101, 130, 26), "FIELD SCOPE", 14, UI.SEA)
	_scale = UI.text(self, Rect2(1155, 101, 86, 26), "", 14, UI.SUB, true)
	_scope.size = size
	_scope.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_scope)
	_site = UI.text(self, Rect2(1030, 324, 218, 26), "", 17)
	_sample = UI.text(self, Rect2(1030, 350, 216, 25), "", 15, UI.SUB)
	UI.panel(self, Rect2(18, 647, 1244, 138))
	_topline = UI.text(self, Rect2(36, 655, 245, 24), "", 15, UI.SEA)
	_message = UI.text(self, Rect2(283, 655, 956, 24), "", 16)
	_help = UI.text(self, Rect2(36, 743, 1206, 28), "", 15, UI.SUB)
	for id in ACTIONS:
		var b := UI.button(self, id, Rect2(0, 0, 100, 43), ACTIONS[id], _press.bind(id), false, 16)
		b.hide()
		_buttons[id] = b
	_buttons.Next.position = Vector2(1030, 385)
	_buttons.Next.size = Vector2(216, 39)
	visibility_changed.connect(_shown)
	_shown()


func bind_expedition(active: Expedition) -> void:
	if active != trip:
		_reset_controls()
		_note = ""
	trip = active
	if is_node_ready():
		_refresh()


func _reset_controls() -> void:
	running = false
	_keys.clear()
	_drag = false


func _shown() -> void:
	if not is_visible_in_tree():
		_reset_controls()
		return
	_refresh()


func _refresh() -> void:
	if not is_visible_in_tree():
		return
	if not view:
		view = View.new()
		view.name = "Canyon"
		add_child(view)
		move_child(view, 0)
	view.present(trip)
	_scope.present(trip, view.yaw)
	_telemetry()
	_layout()


func _telemetry() -> void:
	var s := trip.state
	var p := trip.position()
	var slope := trip.terrain.slope_deg(p.x, p.y)
	var facts := []
	_heading.text = PHASES[s.phase]
	if trip.flying():
		var net := Expedition.THRUST_N / trip.craft_mass_kg() - trip.gravity()
		var stop := pow(minf(s.vertical_mps, 0), 2) / (2 * net) if net > 0 else INF
		var reserve := trip.radar_m() - stop
		facts = [["Radar", UI.distance(trip.radar_m())], ["Vertical", "%+.2f m/s" % s.vertical_mps],
			["Drift", "%.2f m/s" % Vector2(s.vx, s.vz).length()], ["Slope", "%.1f°" % slope],
			["Brake margin", UI.distance(reserve) if is_finite(reserve) and s.fuel_kg > 0 else "No lift"],
			["Hover time", "%.0f s" % (Expedition.EXHAUST_MPS / trip.gravity() *
				log(trip.mass_kg() / (trip.mass_kg() - s.fuel_kg))) if net > 0 else "No lift"],
			["Throttle", "%.0f%%" % (s.throttle * 100.0)]]
	else:
		var rigs: int = s.site.beacons.size() + int(not s.beacon.is_empty())
		facts = [["Contact", "%.2f m/s" % s.impact_mps], ["Slope", "%.1f°" % slope],
			["To hatch", UI.distance(p.distance_to(trip.hatch())) if trip.outside() else "Aboard"],
			["Traverse", UI.distance(s.walk_m + s.drive_m)], ["Surveys", str(s.site.surveys.size())],
			["Beacons", str(rigs)], ["Core case", "%.1f kg" % s.sample_kg]]
		if trip.outside():
			facts[0] = ["Speed", "%.2f m/s" % Vector2(s.p_vx, s.p_vz).length()]
		elif s.phase == "departed":
			facts[0] = ["Altitude", UI.distance(s.y)]
			facts[1] = ["Lift mass", "%.1f kg" % trip.craft_mass_kg()]
	facts.append(["Propellant", "%.1f kg" % s.fuel_kg])
	for i in facts.size():
		_rows[i][0].text = facts[i][0]
		_rows[i][1].text = facts[i][1]
	_fuel.size = Vector2(214.0 * s.fuel_kg / s.start_fuel_kg if s.start_fuel_kg > 0 else 0.0, 5.0)
	_scale.text = UI.distance(_scope.span)
	_site.text = "%s   •   %s" % [trip.target().name, UI.distance(p.distance_to(trip.target_position()))]
	_sample.text = "Core already taken" if trip.target().id in s.site.taken else "%.1f kg  /  available" % trip.target().kg
	_topline.text = "%s    •    %s" % [UI.clock(s.elapsed_s), "LIVE" if running else "PAUSED"]
	_message.text = _context()
	var help := "WASD move   ·   E board   ·   R rover   ·   C core" if trip.outside() else "E step outside   ·   R rover"
	if trip.flying():
		help = "WASD translate   ·   ↑ ↓ throttle   ·   X cut   ·   G guide"
	_help.text = help + ("   ·   Space pause" if s.phase != "landed" else "") + "   ·   Drag to look   ·   Scroll to zoom   ·   Double-click to reset"


func _context() -> String:
	var s := trip.state
	if s.phase == "departed":
		return "Routes to rejoin   •   %.1f kg aboard   •   Advancing time continues guidance" % s.stowed_kg
	if s.route:
		return "Auto traverse   /   " + {"go": "Approach outcrop", "sample": "Reach outcrop and collect",
			"board": "Return to airlock", "rover": "Board rover"}[s.route] + "   •   Use WASD to take over"
	if _note:
		return _note
	if trip.flying():
		if s.fuel_kg <= 0:
			return "No propellant   •   Ballistic motion"
		if not s.guided:
			return "Manual thrust   •   Hold ↑ to brake, or engage guidance"
		if s.phase == "ascent":
			return "Guided climb   •   Return to the orbital transfer at 90 m"
		return "Guided landing   •   Resume for real time or advance 30 seconds to land"
	if trip.outside():
		return "Choose an outcrop with Next site. Use Collect core to travel there and take a sample."
	return "Explore on foot or by rover. Board the lander with your samples to return."


func _layout() -> void:
	var s := trip.state
	var ids: Array
	if trip.flying():
		ids = ["Run", "Jump", "Guide", "Less", "More", "Cut", "Survey"]
	elif s.phase == "landed":
		ids = ["Eva", "Rover", "Survey", "Ascent"]
	elif trip.outside():
		ids = ["Sample", "Beacon", "Survey", "Eva" if s.phase == "rover" else "Rover", "Board", "Go", "Run", "Jump"]
	else:
		ids = ["Reland"]
	_buttons.Run.text = "Pause" if running else "Resume"
	_buttons.Guide.text = "Manual" if s.guided else "Guide"
	_buttons.Eva.text = "Leave rover" if s.phase == "rover" else "Step outside"
	_buttons.Go.text = "Stop" if s.route else "Go to site"
	_buttons.Sample.disabled = trip.target().id in s.site.taken
	_buttons.Rover.disabled = not s.has_rover
	_buttons.Beacon.disabled = not s.has_beacon or not s.beacon.is_empty()
	_buttons.Ascent.disabled = s.fuel_kg <= 0.0
	_buttons.Next.disabled = s.phase == "departed"
	for id in _buttons:
		_buttons[id].visible = id in ids or id == "Next"
	if s.phase == "departed":
		_help.text = "Choose Routes to check fuel and plan the orbital linkup, or turn back for a guided landing."
	_message.position = Vector2(283, 655)
	var width := (1208.0 - 8.0 * (ids.size() - 1)) / ids.size()
	for i in ids.size():
		var b: Button = _buttons[ids[i]]
		b.position = Vector2(36 + (width + 8.0) * i, 690)
		b.size = Vector2(width, 43)
		if b.get_meta("accent", false) != (i == 0):
			b.set_meta("accent", i == 0)
			UI.paint(b, UI.SEA if i == 0 else UI.EDGE, UI.DARK if i == 0 else UI.TEXT)


func _press(id: String) -> void:
	var s := trip.state
	_note = ""
	if id == "Run":
		running = not running
		_refresh()
		return
	if id == "Jump":
		running = false
		step(30.0)
		return
	var op := id.to_lower()
	var value := 0.0
	match id:
		"Guide":
			op = "manual" if s.guided else "guide"
		"Less", "More":
			op = "throttle"
			value = s.throttle + (0.05 if id == "More" else -0.05)
		"Next":
			op = "target"
			value = (s.target + 1) % Expedition.Terrain.OUTCROPS.size()
		"Go":
			op = "stop" if s.route else "go"
		"Ascent":
			op = "ascend"
	if not trip.command(op, value):
		_note = "That operation is unavailable in the current state."
	else:
		if op == "survey":
			var record: Dictionary = s.site.surveys.back()
			_note = "Survey recorded   •   Datum %+.1f m   /   slope %.1f°" % [record.height_m, record.slope_deg]
		elif op == "sample" and not s.route:
			_note = "%s collected   •   %.1f kg in the sample case" % [trip.target().name, s.sample_kg]
		elif op == "beacon":
			_note = "Beacon deployed   •   It will remain here for the next expedition."
		running = op == "ascend" or not s.route.is_empty() or (running and trip.flying())
		changed.emit()
	_refresh()


func step(seconds: float) -> void:
	var axes := Vector2(float(KEY_D in _keys) - float(KEY_A in _keys),
			float(KEY_S in _keys) - float(KEY_W in _keys))
	var trim := float(KEY_UP in _keys) - float(KEY_DOWN in _keys)
	var before: String = trip.state.phase
	var route: String = trip.state.route
	var local := axes.rotated(-view.yaw)
	var elapsed: float = pilot.call(seconds, local, trim) if pilot.is_valid() else trip.advance(seconds, local, trim)
	if elapsed <= 0:
		return
	if before != trip.state.phase or (route and not trip.state.route):
		running = false
		_note = ""
	advanced.emit(elapsed)
	if before != trip.state.phase or route != trip.state.route:
		changed.emit()
	_refresh()


func _physics_process(delta: float) -> void:
	if running and is_visible_in_tree():
		step(delta)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not view:
		return
	if event is InputEventKey and not event.echo:
		if event.keycode in [KEY_A, KEY_S, KEY_D, KEY_W, KEY_UP, KEY_DOWN]:
			if event.pressed:
				if not (trip.flying() or trip.outside()):
					return
				_keys[event.keycode] = true
				running = true
				_note = ""
			else:
				_keys.erase(event.keycode)
		elif event.pressed:
			var shortcuts := {KEY_SPACE: "Run", KEY_G: "Guide", KEY_X: "Cut",
				KEY_E: "Board" if trip.outside() else "Eva", KEY_C: "Sample", KEY_R: "Rover"}
			if event.keycode not in shortcuts:
				return
			var action: String = shortcuts[event.keycode]
			if not _buttons[action].visible or _buttons[action].disabled:
				return
			_press(action)
		else:
			return
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_drag = false
			return
		if not event.pressed or not CLEAR.has_point(event.position):
			return
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if event.double_click:
					view.yaw = View.DEFAULT_YAW
					view.pitch = View.DEFAULT_PITCH
					view.zoom = 1.0
				else:
					_drag = true
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				view.zoom = clampf(view.zoom * (0.9 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.11), 0.32, 3.8)
			_:
				return
		_refresh()
	elif event is InputEventMouseMotion and _drag:
		view.yaw -= event.relative.x * 0.005
		view.pitch = clampf(view.pitch + event.relative.y * 0.005, -0.39, 1.24)
		_refresh()
	else:
		return
	get_viewport().set_input_as_handled()

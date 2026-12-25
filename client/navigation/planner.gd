extends Control
# Drafts are local to the planning desk. Arming commits a queue to the fleet.
const UI = preload("res://client/program/palette.gd")
const Flight = preload("res://core/flight/vehicle.gd")
const Forecast = preload("res://core/navigation/planner.gd")
const Orbit = preload("res://client/program/orbit_map.gd")
const ORIGIN := Vector2(606, 387)
signal navigate(page: String)
signal message(text: String)
signal paused

var fleet
var advance_clock := Callable()
var result: Dictionary = {}
var source_vehicle
var solution_target
var issue := ""
var nodes: Array = []
var cursor := -1
var source := -1
var epoch := -1.0
var history := []
var boxes := {}
var header: Label
var heading: Label
var note: Label
var summary: Label
var explain: Label


func _ready() -> void:
	header = UI.text(self, Rect2(46, 111, 267, 41), "Maneuvers", 26)
	heading = UI.text(self, Rect2(45, 154, 266, 28), "", 15, UI.SEA)
	UI.button(self, "Prev", Rect2(44, 200, 46, 39), "←", step_node.bind(-1))
	note = UI.text(self, Rect2(100, 203, 158, 33), "", 16)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.button(self, "Next", Rect2(270, 200, 46, 39), "→", step_node.bind(1))
	var values := [["Delay", "Ignition   /   +s", "60"], ["Tangent", "East   /   m/s", "50"],
		["Radial", "Up   /   m/s", "0"]]
	for i in values.size():
		var y := 260 + 62 * i
		var field := LineEdit.new()
		field.name = values[i][0]
		field.position = Vector2(186, y)
		field.size = Vector2(130, 44)
		field.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		field.add_theme_stylebox_override("normal", UI.box(UI.DARK, 7, UI.EDGE))
		field.text = values[i][2]
		field.text_submitted.connect(func(_copy: String): change("apply"))
		field.expand_to_text_length = false
		add_child(field)
		boxes[field.name] = field
		UI.text(self, Rect2(45, y + 3, 140, 38), values[i][1], 16, UI.SUB)
	for spec in [["Add", "+  Add burn", 0, 0, "add"], ["Apply", "Update", 1, 0, "apply"],
		["Remove", "Remove", 0, 1, "remove"], ["Undo", "Undo", 1, 1, "undo"]]:
		UI.button(self, spec[0], Rect2(44 + 141 * spec[2], 453 + 56 * spec[3], 132, 44),
			spec[1], change.bind(spec[4]))
	UI.button(self, "Preview", Rect2(44, 578, 273, 47), "Preview flight", predict)
	UI.button(self, "Commit", Rect2(44, 637, 273, 47), "Arm sequence", commit, true)
	UI.button(self, "Cancel", Rect2(44, 697, 273, 47), "Cancel active burns", cancel)
	summary = UI.text(self, Rect2(364, 101, 482, 34), "FLIGHT PREVIEW", 16, UI.SEA)
	explain = UI.text(self, Rect2(363, 590, 488, 82), "", 16)
	explain.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.button(self, "Step", Rect2(366, 697, 231, 47), "To next event", fly.bind(false))
	UI.button(self, "Finish", Rect2(608, 697, 239, 47), "Fly to last cutoff", fly.bind(true), true)
	UI.text(self, Rect2(907, 111, 320, 32), "RENDEZVOUS TARGET", 15, UI.SEA)
	UI.button(self, "PrevTarget", Rect2(906, 158, 43, 42), "←", cycle_target.bind(-1))
	UI.button(self, "NextTarget", Rect2(1192, 158, 43, 42), "→", cycle_target.bind(1))
	UI.button(self, "Solve", Rect2(906, 434, 329, 49), "Plan rendezvous", solve, true)
	UI.button(self, "Approach", Rect2(906, 697, 329, 47), "Start final approach   →", navigate.emit.bind("Port"))


func present(world) -> void:
	fleet = world
	var changed: bool = source != world.selected or source_vehicle != world.active()
	source_vehicle = world.active()
	var problem: String = fleet.forecast_issue()
	if problem != issue:
		result = {}
	issue = problem
	if solution_target and (issue or solution_target != fleet.target()):
		# A target's planned departure can change while the world is paused.
		# Drop a stale generated solution. Preserve any hand-edited sequence.
		if not fleet.queue().pending():
			nodes = []
			cursor = -1
		result = {}
		solution_target = null
	if changed or world.clock_s != epoch:
		if changed:
			solution_target = null
			nodes = []
			history.clear()
			cursor = -1
		result = {}
		source = world.selected
		epoch = world.clock_s
		if world.queue().pending():
			nodes = world.queue().nodes.duplicate(true)
			cursor = 0
		focus_node()
	refresh()


func cycle_target(delta: int) -> void:
	var all := [fleet.LOOM]
	for i in fleet.ships.size():
		if i != source:
			all.append(i)
	var index := posmod(all.find(fleet.targets[source]) + delta, all.size())
	fleet.select_target(all[index])
	issue = fleet.forecast_issue()
	solution_target = null
	result = {}
	refresh()


func focus_node() -> void:
	if not nodes.is_empty():
		cursor = clampi(cursor, 0, nodes.size() - 1)
		var burn: Dictionary = nodes[cursor]
		$Delay.text = String.num(burn.offset_s, 3)
		$Tangent.text = String.num(burn.tangential_mps, 5)
		$Radial.text = String.num(burn.radial_mps, 5)
	else:
		cursor = -1


func step_node(direction: int) -> void:
	cursor += direction
	focus_node()
	refresh()


func remember() -> void:
	history.append([nodes.duplicate(true), cursor])


func change(action: String) -> void:
	solution_target = null
	if action == "undo":
		if history.is_empty():
			return
		var old = history.pop_back()
		nodes = old[0]
		cursor = old[1]
	elif action == "remove":
		if cursor == -1:
			return
		remember()
		nodes.remove_at(cursor)
	else:
		for field in boxes.values():
			if not field.text.is_valid_float() or not is_finite(field.text.to_float()):
				message.emit("Enter a number for each burn field")
				return
		var node := {"offset_s": $Delay.text.to_float(), "tangential_mps": $Tangent.text.to_float(),
			"radial_mps": $Radial.text.to_float()}
		remember()
		if action == "add" or cursor == -1:
			nodes.append(node)
			cursor = nodes.size() - 1
		else:
			nodes[cursor] = node
	result = {}
	focus_node()
	refresh()


func predict() -> void:
	result = Forecast.preview(fleet.active(), nodes, fleet.target() if issue.is_empty() else null)
	refresh()


func solve() -> void:
	result = fleet.rendezvous()
	if result.ok:
		solution_target = fleet.target()
		remember()
		nodes = result.nodes.duplicate(true)
		cursor = 0
		focus_node()
	refresh()


func commit() -> void:
	if not result.get("ok", false):
		predict()
	if not result.ok:
		return
	if fleet.schedule(nodes):
		message.emit("Sequence armed   •   Paused")
		paused.emit()
	else:
		result = {"ok": false, "reason": fleet.queue().reason}
	refresh()


func cancel() -> void:
	fleet.cancel_plan()
	result = {}
	message.emit("Flight plan cancelled")
	refresh()


func fly(finish: bool) -> void:
	var plan = fleet.queue()
	if not plan.pending():
		return
	var jump: float = plan.remaining_s(fleet.active()) if finish else plan.next_offset_s(fleet.active())
	# An ignition at the current epoch takes effect on the next physics step.
	var seconds := jump if jump > 0 else Flight.DT
	if advance_clock.is_valid():
		advance_clock.call(seconds, advanced)
	else:
		fleet.advance(seconds)
		advanced()


func advanced() -> void:
	paused.emit()
	epoch = fleet.clock_s
	result = {}
	message.emit("Maneuver clock advanced")
	refresh()


func refresh() -> void:
	var planned: bool = fleet.queue().pending()
	var preview: bool = result.get("ok", false)
	heading.text = "%02d   /   %s" % [source + 1, fleet.design().name]
	note.text = "New burn" if cursor < 0 else "Burn %d of %d" % [cursor + 1, nodes.size()]
	$Prev.disabled = cursor <= 0
	$Next.disabled = cursor < 0 or cursor == nodes.size() - 1
	$Apply.disabled = cursor < 0
	$Remove.disabled = cursor < 0
	$Undo.disabled = history.is_empty()
	$Preview.disabled = nodes.is_empty()
	$Commit.disabled = nodes.is_empty() or (planned and fleet.queue().nodes == nodes)
	$Cancel.disabled = not planned
	$Solve.disabled = not issue.is_empty()
	$Approach.disabled = not issue.is_empty()
	$Finish.disabled = not planned
	$Step.disabled = not planned
	$PrevTarget.disabled = fleet.ships.size() < 2
	$NextTarget.disabled = fleet.ships.size() < 2
	$Commit.text = "Replace armed plan" if planned else "Arm sequence"
	$Step.text = "To cutoff" if fleet.queue().active else "To ignition"
	summary.text = "ARMED   /   " + UI.clock(fleet.queue().remaining_s(fleet.active())) + "   TO CUTOFF" if planned else "PREVIEW   /   PAUSED"
	explain.add_theme_color_override("font_color", UI.TEXT)
	if result.has("reason") and not preview:
		explain.text = result.reason
		explain.add_theme_color_override("font_color", UI.SUN)
	elif issue and not preview:
		explain.text = issue
		explain.add_theme_color_override("font_color", UI.SUN)
	elif planned:
		explain.text = "Current flight is armed. Advance to each ignition and cutoff, or fly the complete sequence. Manual commands cancel the plan."
	elif preview:
		explain.text = "After %.1f s   •   %.1f kg propellant left\nAp  %s     Pe  %s" % [result.duration_s, result.final.fuel_kg, UI.distance(result.final.apoapsis_m) if result.final.bound else "Escape", UI.distance(result.final.periapsis_m)]
	elif not nodes.is_empty():
		explain.text = "Check your separation and speed. Start final approach for guided docking, or take control of the translation thrusters."
	else:
		explain.text = "Choose Plan rendezvous for a 1 km stand-off. Or add burns using seconds from now, eastward speed change and outward radial speed change."
	queue_redraw()


func text_at(x: float, y: float, copy: String, size := 17, color := UI.TEXT, w := -1, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(ThemeDB.fallback_font, Vector2(x, y), copy, align, w, size, color)


func row(y: float, name: String, value: String, color := UI.TEXT) -> void:
	text_at(906, y, name, 16, UI.SUB)
	text_at(1022, y, value, 17, color, 212, HORIZONTAL_ALIGNMENT_RIGHT)


func position_at(angle: float, radius: float) -> Vector2:
	return ORIGIN + Vector2(sin(angle), -cos(angle)) * radius


func track(state: Dictionary, ratio: float, color: Color) -> void:
	var elements := Orbit.orbit(state)
	if elements.p <= 0:
		return
	var last := Vector2.ZERO
	for i in 321:
		var theta := TAU * i / 320.0
		var den: float = 1.0 + elements.e * cos(theta)
		if den <= 0.0:
			last = Vector2.ZERO
			continue
		var r: float = elements.p / den
		var at := position_at(theta + elements.peri_angle, r * ratio)
		if last != Vector2.ZERO and r >= Flight.RADIUS and ORIGIN.distance_to(at) <= 236:
			draw_line(last, at, color, 1.2, true)
		last = at


func _draw() -> void:
	if not fleet:
		return
	draw_rect(Rect2(0, 72, 1280, 728), UI.DARK)
	draw_style_box(UI.box(UI.PANEL, 10, UI.EDGE), Rect2(21, 94, 319, 674))
	draw_style_box(UI.box(UI.PANEL, 10, UI.EDGE), Rect2(883, 94, 375, 674))
	var ship: Dictionary = fleet.active().state
	var target: Dictionary = fleet.target().state
	var preview: bool = result.get("ok", false)
	var far := maxf(ship.altitude_m, target.altitude_m) if not issue else float(ship.altitude_m)
	if preview:
		for point in result.path:
			far = maxf(far, point.altitude_m)
	var ratio := 194.0 / (Flight.RADIUS + far)
	var radius := Flight.RADIUS * ratio
	var rng := RandomNumberGenerator.new()
	rng.seed = 380
	for i in 230:
		draw_circle(Vector2(rng.randf_range(354, 860), rng.randf_range(138, 582)),
			rng.randf_range(0.35, 1.12), Color("65889c"))
	draw_circle(ORIGIN, radius, Color("133047"))
	draw_arc(ORIGIN, radius, 0, TAU, 256, Color("4a98b2"), 2, true)
	draw_arc(ORIGIN, radius * 0.94, PI * 0.8, PI * 1.8, 160, Color("195169"), 7, true)
	if not issue:
		track(target, ratio, UI.SUN.darkened(0.25))
	track(ship, ratio, UI.SUB)
	if preview:
		var points := PackedVector2Array()
		for s in result.path:
			points.append(position_at(s.angle_rad, (Flight.RADIUS + s.altitude_m) * ratio))
		if points.size() > 1:
			draw_polyline(points, Color(UI.SEA, 0.7), 2.3, true)
		draw_circle(points[-1], 9, UI.SEA, false, 2.0, true)
	var vessel := position_at(ship.angle_rad, (ship.altitude_m + Flight.RADIUS) * ratio)
	var aim := position_at(target.angle_rad, (target.altitude_m + Flight.RADIUS) * ratio)
	if not issue:
		draw_rect(Rect2(aim - Vector2(6,6), Vector2(12,12)), UI.SUN, false, 3.0, true)
	draw_circle(vessel, 6, UI.TEXT, true, -1.0, true)
	draw_circle(vessel, 10, UI.SEA, false, 1.8, true)
	text_at(495, 351, "VELA   /   TRACK", 15, UI.SUB, 222, HORIZONTAL_ALIGNMENT_CENTER)
	text_at(493, 397, UI.distance(ship.altitude_m), 28, UI.TEXT, 226, HORIZONTAL_ALIGNMENT_CENTER)
	text_at(493, 428, "%.1f kg fuel" % ship.fuel_kg, 17, UI.SEA, 226, HORIZONTAL_ALIGNMENT_CENTER)
	text_at(956, 184, fleet.target_name(), 17, UI.TEXT, 228, HORIZONTAL_ALIGNMENT_CENTER)
	var rel: Dictionary = fleet.relative()
	var phase := Forecast.phasing(fleet.active(), fleet.target()) if not issue else {"ok": false}
	row(240, "Separation", UI.distance(rel.distance_m), UI.SUN)
	row(280, "Relative speed", "%.3f m/s" % rel.relative_mps)
	row(320, "Closing", "%+.3f m/s" % rel.closing_mps)
	row(360, "Phase angle", "%.2f°" % phase.phase_deg if phase.ok else "—")
	var gap := "—"
	if phase.ok:
		gap = UI.clock(phase.wait_s) if phase.wait_defined else "Phasing burn"
	row(400, "Forecast" if issue else "Est. wait", "Own craft" if issue else gap)
	var forecast: Dictionary = result if preview else {}
	var plan = fleet.queue()
	text_at(906, 523, "FORECAST" if preview else "ARMED" if plan.pending() else "BURN ESTIMATES", 15, UI.SEA)
	var dv := "—"
	var cost := "—"
	var close := "—"
	if preview:
		dv = "%.1f m/s" % forecast.delta_v_mps
		cost = "%.2f kg" % forecast.fuel_kg
		if forecast.closest:
			close = UI.distance(forecast.closest.distance_m)
	elif plan.pending():
		dv = "%.1f m/s" % plan.delta_v_mps
		cost = "%.2f kg" % plan.fuel_kg
	row(563, "Total Δv", dv)
	row(602, "Propellant", cost)
	row(641, "Closest pass", close)

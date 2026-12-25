extends Control

const UI = preload("res://client/program/palette.gd")
const Vehicle = preload("res://core/flight/vehicle.gd")
const MU := Vehicle.MU
const R := Vehicle.RADIUS
const CENTER := Vector2(456, 439)
var fleet
var zoom := 1.0
var markers := {}
signal focus(index: int)
signal navigate(page: String)


func _ready() -> void:
	UI.button(self, "Plan", Rect2(933, 674, 286, 45), "Maneuvers    →", navigate.emit.bind("Plan"), true)
	UI.button(self, "Flight", Rect2(933, 730, 286, 45), "Flight controls", navigate.emit.bind("Flight"))
	UI.button(self, "In", Rect2(30, 712, 51, 46), "+", change_zoom.bind(1.25))
	UI.button(self, "Out", Rect2(90, 712, 51, 46), "−", change_zoom.bind(0.8))
	UI.button(self, "Fit", Rect2(150, 712, 83, 46), "Reset", change_zoom.bind(0.0))


func change_zoom(factor: float) -> void:
	zoom = 1.0 if factor == 0 else zoom * factor
	queue_redraw()


func present(world) -> void:
	fleet = world
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			change_zoom(1.15)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			change_zoom(1 / 1.15)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			for i in markers:
				if event.position.distance_to(markers[i]) < 15:
					focus.emit(i)
					break


func label(x: float, y: float, copy: String, size := 17, color := UI.TEXT) -> void:
	draw_string(ThemeDB.fallback_font, Vector2(x, y), copy, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


static func orbit(state: Dictionary) -> Dictionary:
	# Two-body osculating conic in the equatorial plane. The direction is
	# measured in the same inertial basis as the surface flight integrator.
	var radius: float = R + state.altitude_m
	var h: float = radius * state.horizontal_mps
	var p: float = h * h / MU
	var ex: float = p / radius - 1.0
	var ey: float = h * state.vertical_mps / MU
	var e := sqrt(ex * ex + ey * ey)
	return {"p": p, "e": e, "peri_angle": state.angle_rad - atan2(ey, ex)}


func position_at(angle: float, r: float) -> Vector2:
	return CENTER + Vector2(sin(angle), -cos(angle)) * r


func _draw() -> void:
	if fleet == null:
		return
	draw_rect(Rect2(0, 0, 1280, 800), UI.DARK)
	var s: Dictionary = fleet.active().state
	var far: float = s.altitude_m + R
	if is_finite(s.apoapsis_m) and s.apoapsis_m > 0:
		far = maxf(far, R + s.apoapsis_m)
	var scale := 275.0 * zoom / maxf(R, far)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for i in 330:
		draw_circle(Vector2(rng.randf_range(0, 910), rng.randf_range(75, 800)), rng.randf_range(0.3, 1.25), Color("7191a9"))
	for i in 5:
		draw_arc(CENTER, scale * R * (1.0 + i * 0.125), 0.0, TAU, 256, UI.EDGE, 1, true)
	draw_circle(CENTER, R * scale, Color("153953"))
	draw_arc(CENTER, R * scale, 0, TAU, 256, Color("67bad2"), 2, true)
	draw_arc(CENTER, R * scale * 0.985, 0, PI, 112, Color("20536b"), 5, true)
	label(422, 447, "VELA", 25, UI.SUB)
	markers.clear()
	for i in fleet.ships.size():
		var other = fleet.ships[i].state
		var pos := position_at(other.angle_rad, (other.altitude_m + R) * scale)
		markers[i] = pos
		if i != fleet.selected:
			draw_circle(pos, 5, UI.SUN)
			label(pos.x + 10, pos.y + 4, "%02d" % (i + 1), 14, UI.SUN)
	var station: Dictionary = fleet.loom.state
	var dock := position_at(station.angle_rad, (station.altitude_m + R) * scale)
	draw_rect(Rect2(dock - Vector2(5, 5), Vector2(10, 10)), UI.SUN, false, 2, true)
	label(dock.x + 12, dock.y + 4, "Loom", 15, UI.SUN)
	var elements := orbit(s)
	var prev := Vector2.ZERO
	if elements.p > 0:
		for j in 513:
			var a := j * TAU / 512.0
			var denominator: float = 1.0 + elements.e * cos(a)
			if denominator <= 0.0:
				prev = Vector2.ZERO
				continue
			var r: float = elements.p / denominator
			if r < R:
				prev = Vector2.ZERO
				continue
			var point := position_at(a + elements.peri_angle, r * scale)
			if prev != Vector2.ZERO:
				draw_line(prev, point, UI.SEA, 2.0, true)
			prev = point
		if elements.e < 1 and elements.e > 0.000001:
			for k in 2:
				var pos := position_at(elements.peri_angle + PI * k,
					elements.p / (1.0 + elements.e * (1 - 2 * k)) * scale)
				draw_circle(pos, 5, UI.TEXT, false, 2)
				label(pos.x + 9, pos.y - 7, "Pe" if not k else "Ap", 14)
	var here: Vector2 = markers[fleet.selected]
	draw_circle(here, 11, UI.SEA, false, 2, true)
	draw_circle(here, 6, UI.TEXT)
	label(31, 116, "ORBITAL MAP   /   VELA", 16, UI.SEA)
	label(31, 146, "Two-body coast   •   drag and future burns excluded", 16, UI.SUB)
	draw_rect(Rect2(897, 72, 383, 728), UI.PANEL)
	label(934, 133, "ACTIVE VESSEL     /     %02d" % (fleet.selected + 1), 15, UI.SEA)
	label(934, 190, str(fleet.design().name).left(18), 30)
	var rows := [
		["Altitude", UI.distance(s.altitude_m)], ["Speed", "%.1f m/s" % s.speed_mps],
		["Apoapsis", UI.distance(s.apoapsis_m) if s.bound else "Escape"], ["Periapsis", UI.distance(s.periapsis_m)],
		["Eccentricity", "%.4f" % elements.e], ["Elapsed", UI.clock(s.elapsed_s)]]
	for i in rows.size():
		label(934, 249 + i * 52, rows[i][0], 16, UI.SUB)
		label(1080, 249 + i * 52, rows[i][1], 17)
		draw_line(Vector2(934, 264 + i * 52), Vector2(1220, 264 + i * 52), UI.EDGE)
	label(934, 592, "Tangential Δv to circular speed", 16, UI.SUB)
	var target := sqrt(MU / (R + s.altitude_m))
	label(934, 632, "%+.1f m/s" % (target - s.horizontal_mps), 25, UI.SEA)
	label(934, 661, "Also cancel radial motion.", 15, UI.SUB)

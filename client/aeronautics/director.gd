extends Control
## Body-centred synthetic vision. Local +X is right, +Y forward, +Z up.
## Perspective lines and ground-velocity cues share the shader projection.
const UI = preload("res://client/program/palette.gd")
const F = preload("res://core/rigid/frame.gd")
const SKY = preload("res://client/aeronautics/synthetic.gdshader")
const CENTER := Vector2(282, 176)
const FOCAL := 404.0
const INK := Color("061221")
const TAPE := Color("061529bb")
var cues := {}
var _surface := ShaderMaterial.new()
var _r := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = CENTER * 2.0
	clip_contents = true
	_surface.shader = SKY
	_surface.set_shader_parameter("half_size", CENTER)
	_surface.set_shader_parameter("focal", FOCAL)
	var sky := ColorRect.new()
	sky.name = "Sight"
	sky.size = size
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky.show_behind_parent = true
	sky.material = _surface
	add_child(sky)


static func project(body: Array) -> Vector2:
	if body[1] <= 0.0:
		return Vector2.INF
	return CENTER + Vector2(body[0] / body[1], -body[2] / body[1]) * FOCAL


func _cue(key: String, inverse: Array, world: Array) -> void:
	var pixel := project(F.rotate(inverse, world))
	if pixel.is_finite() and Rect2(86, 47, 392, 274).has_point(pixel):
		cues[key] = pixel


func present(s: Dictionary, reading: Dictionary) -> void:
	_r = reading
	var back := F.conjugate(s.attitude_q)
	var site: Dictionary = reading.options.runway
	var up: Array = reading.runway_axes.up
	var ahead: Array = reading.runway_axes.forward
	var side: Array = reading.runway_axes.right
	var radius: float = s.environment.radius_m
	var near_site := F.dot(up, reading.up) > 0.0
	_surface.set_shader_parameter("near_site", near_site)
	_surface.set_shader_parameter("up", F.vector(F.rotate(back, reading.up)).normalized())
	_surface.set_shader_parameter("right_axis", F.vector(F.rotate(back, side)))
	_surface.set_shader_parameter("along_axis", F.vector(F.rotate(back, ahead)))
	_surface.set_shader_parameter("position_m", Vector2(reading.cross_m, reading.along_m))
	_surface.set_shader_parameter("dimensions", Vector2(site.width_m, site.length_m))
	_surface.set_shader_parameter("altitude_m", s.altitude_m)
	_surface.set_shader_parameter("radius_m", radius)
	cues.clear()
	if reading.ground_mps > 0.0 and not reading.on_ground:
		_cue("path", back, reading.ground_relative)
	var distance: float = site.aim_m + site.threshold_m
	if near_site and absf(distance) < radius and not reading.on_ground:
		var aim := F.add(F.scale(up, sqrt(radius * radius - distance * distance)), ahead, distance)
		var offset := F.add(aim, s.position_m, -1.0)
		if F.dot(offset, aim) < 0:
			_cue("aim", back, offset)
	queue_redraw()


func _text(at: Vector2, value: String, hue := UI.TEXT, points := 13) -> void:
	var font := get_theme_default_font()
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	var from := (at + Vector2(-width * 0.5, points * 0.36)).round()
	draw_string_outline(font, from, value, HORIZONTAL_ALIGNMENT_LEFT, -1, points, 3, INK)
	draw_string(font, from, value, HORIZONTAL_ALIGNMENT_LEFT, -1, points, hue)


static func _vacant(point: Vector2) -> bool:
	var relative := (point - CENTER).abs()
	return relative.length() < 118.0 and (relative.x > 99.0 or relative.y > 19.0)


func _ladder() -> void:
	var right := Vector2.RIGHT.rotated(-_r.bank)
	var down := Vector2.DOWN.rotated(-_r.bank)
	for degree in range(-85, 90, 5):
		var difference: float = _r.pitch - deg_to_rad(degree)
		if absf(difference) > (0.72 if degree == 0 else 0.25):
			continue
		var point := CENTER + down * (FOCAL * tan(difference))
		var major := degree % 10 == 0
		var length := 56.0 if major else 26.0
		if degree == 0:
			draw_line(point - right * 366, point + right * 366, Color("f6fccf"), 1.8, true)
			continue
		for side in [-1, 1]:
			var start: Vector2 = point + right * (side * 9)
			var end: Vector2 = point + right * (side * length)
			if not _vacant((start + end) * 0.5):
				continue
			if degree > 0:
				draw_line(start, end, Color("eff6ffc9"), 1.5, true)
			else:
				draw_dashed_line(start, end, Color("eff6ffc9"), 1.5, 6, true, true)
			if not major:
				continue
			draw_line(end, end + down * (6 * signi(degree)), UI.TEXT, 1.5, true)
			var label: Vector2 = end + right * (side * 18)
			if _vacant(label):
				_text(label, str(absi(degree)), UI.TEXT, 13)


func _roll() -> void:
	draw_arc(CENTER, 134, deg_to_rad(-150), deg_to_rad(-30), 64, Color("dceffd91"), 1.0, true)
	for degrees in [-60, -45, -30, -20, -10, 0, 10, 20, 30, 45, 60]:
		var radius := Vector2.UP.rotated(deg_to_rad(degrees))
		var major: bool = degrees % 30 == 0
		draw_line(CENTER + radius * 134, CENTER + radius * (148 if major else 141), UI.TEXT, 2.0, true)
		if major and degrees:
			_text(CENTER + radius * 162, str(absi(degrees)))
	var up := Vector2.UP.rotated(-_r.bank)
	var side := up.orthogonal() * 6
	var needle := PackedVector2Array([CENTER + up * 133, CENTER + up * 121 + side, CENTER + up * 121 - side])
	draw_colored_polygon(needle, UI.SUN)
	_text(Vector2(CENTER.x, 15), "%+.1f°" % (_r.bank_deg if absf(_r.bank_deg) > 0.05 else 0.0), UI.SUN, 16)


func _marker() -> void:
	if cues.has("aim"):
		var outline := PackedVector2Array()
		for i in 5:
			outline.append(cues.aim + Vector2.UP.rotated(i * 0.5 * PI) * 17)
		draw_polyline(outline, INK, 4, true)
		draw_polyline(outline, UI.SUN, 2.0, true)
	if cues.has("path"):
		var here: Vector2 = cues.path
		for width in [4.5, 2]:
			var hue := INK if width > 2 else UI.SEA
			draw_arc(here, 8, 0, TAU, 48, hue, width, true)
			for axis in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP]:
				draw_line(here + axis * 8, here + axis * 17, hue, width, true)
	for side in [-1, 1]:
		var line := PackedVector2Array([CENTER + Vector2(side * 89, 0), CENTER + Vector2(side * 32, 0),
			CENTER + Vector2(side * 32, 9)])
		draw_polyline(line, INK, 7, true)
		draw_polyline(line, UI.TEXT, 3, true)
	draw_circle(CENTER, 4.5, INK)
	draw_circle(CENTER, 2.5, UI.TEXT)


func _tape_number(at: Vector2, label: String, points: int, width: float) -> void:
	# Keep the scale and the units printed above the tape, even at orbital speeds.
	var font := get_theme_default_font()
	while points > 1 and font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x > width:
		points -= 1
	_text(at, label, UI.TEXT, points)


func _tape(speed: bool) -> void:
	var value: float = _r.airspeed_mps if speed else _r.altitude_m
	var target: float = _r.guidance.get("speed_mps", _r.trial.airspeed_mps) if speed else _r.trial.altitude_m
	var spacing := 5.0 if speed else 10.0
	var factor := 26.0 / spacing
	var side := 1.0 if speed else -1.0
	var x := 74.0 if speed else size.x - 74.0
	var center := x - side * 33.0
	draw_rect(Rect2(center - 33, 38, 66, 276), TAPE)
	_text(Vector2(center, 20), "TAS   m/s" if speed else "ALT   m", UI.TEXT, 13)
	for n in range(-5, 7):
		var mark := floorf(value / spacing) * spacing + n * spacing
		var y := CENTER.y - (mark - value) * factor
		if (speed and mark < 0) or y < 47 or y > 306:
			continue
		var major := fposmod(mark, spacing * 2.0) == 0.0
		draw_line(Vector2(x, y), Vector2(x - side * (13 if major else 7), y), UI.SUB, 1.5)
		if major and absf(y - CENTER.y) > 21:
			# Leave three pixels for the outline before the major tick.
			_tape_number(Vector2(center - side * 5, y), "%.0f" % mark, 14, 44)
	var y := clampf(CENTER.y - (target - value) * factor, 42, 309)
	if speed or _r.status not in ["Final", "Flare", "Rollout", "Parked"]:
		var tip := Vector2(x + 2 * side, y)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(side * 9, -6), tip + Vector2(side * 9, 6)]), UI.SEA)
	var readout := Rect2(center - 36, CENTER.y - 17, 72, 34)
	draw_rect(readout, INK)
	draw_rect(readout, UI.TEXT, false, 1.5)
	_tape_number(Vector2(center, CENTER.y), "%.1f" % value, 18, readout.size.x - 8)
	var climb: float = _r.climb_mps if absf(_r.climb_mps) > 0.05 else 0.0
	_text(Vector2(center, 332), "GS %.1f" % _r.ground_mps if speed else "%+.1f m/s" % climb, UI.SEA, 14)


func _draw() -> void:
	if not _r:
		return
	_ladder()
	_roll()
	_marker()
	_tape(true)
	_tape(false)
	var lock := Vector2(CENTER.x, 328)
	draw_rect(Rect2(lock - Vector2(87, 10), Vector2(174, 20)), TAPE)
	for side in [-1, 1]:
		var mark := lock + Vector2(side * 11, 0)
		draw_line(mark + Vector2.UP * 8, mark + Vector2.DOWN * 8, UI.TEXT, 1.5)
	if _r.airspeed_mps > 0:
		var point := lock + Vector2(clampf(_r.beta_deg * 5, -79, 79), 0)
		draw_circle(point, 6.0, UI.SUN if absf(_r.beta_deg) > 2.2 else UI.SEA)

extends Control
## Passive surface-relative instrument. No camera, simulator or input ownership.
const Readings = preload("res://core/flightline/readings.gd")
const EXTENT := Vector2(240, 180)
const CENTER := Vector2(120, 90)
const RADIUS := 63.0
const INK := Color("101922")
const GLASS := Color("0c1b20")
const STEEL := Color("465661")
const SILVER := Color("aabcc3")
const PAPER := Color("fff4d6")
const MINT := Color("8cf1c7")
const AMBER := Color("ffca60")
var reading := {}
var motion := "still"
var marker := CENTER
var _sphere := ShaderMaterial.new()
var _throttle := 0.0


func _init() -> void:
	size = EXTENT
	custom_minimum_size = EXTENT
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	var face := ColorRect.new()
	face.name = "Horizon"
	face.size = Vector2.ONE * RADIUS * 2.0
	face.position = CENTER - Vector2.ONE * RADIUS
	face.show_behind_parent = true
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sphere.shader = preload("res://client/sandbox/pilot_dial/horizon.gdshader")
	face.material = _sphere
	add_child(face)
	_label("Reference", Rect2(43, 3, 62, 24), "SURFACE", 12, SILVER)
	_label("Speed", Rect2(106, 1, 91, 27), "—", 17, MINT)
	_label("Request", Rect2(2, 43, 48, 19), "Throttle", 12, PAPER)
	_label("Throttle", Rect2(2, 115, 48, 22), "—", 14, MINT)
	_label("Output", Rect2(190, 43, 48, 19), "Thrust", 12, PAPER)
	_label("Thrust", Rect2(190, 60, 48, 21), "—", 15, MINT)
	_label("ForceUnit", Rect2(190, 78, 48, 17), "kN", 12, SILVER)
	_label("Elevation", Rect2(190, 98, 48, 18), "Pitch", 12, PAPER)
	_label("Pitch", Rect2(190, 115, 48, 22), "—", 14, PAPER)
	_label("Course", Rect2(74, 156, 39, 22), "HDG", 12, SILVER)
	_label("Heading", Rect2(113, 154, 53, 25), "—", 17, MINT)


func _label(id: String, box: Rect2, initial: String, points: int, tint: Color) -> void:
	var label := Label.new()
	label.name = id
	label.position = box.position
	label.size = box.size
	label.text = initial
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", tint)
	add_child(label)


func present(craft) -> void:
	var state: Dictionary = craft.state
	reading = Readings.attitude(craft)
	var path: Vector3 = reading.path
	motion = "still" if path.is_zero_approx() else ("forward" if path.y >= 0.0 else "rear")
	# Project onto the fixed instrument face. Leave the symbol inside the rim.
	marker = CENTER + Vector2(path.x, -path.z) * (RADIUS - 12.0)
	var pitch := deg_to_rad(reading.pitch_deg)
	var bank := deg_to_rad(reading.bank_deg)
	_sphere.set_shader_parameter("local_up", Vector3(sin(bank) * cos(pitch), sin(pitch), cos(bank) * cos(pitch)))
	var speed: float = reading.speed_mps
	# Promote units before rounding would add another digit to a readout.
	$Speed.text = "%.1f m/s" % speed if speed < 9999.95 else "%.1f km/s" % (speed / 1000.0)
	$Pitch.text = "%+d°" % roundi(reading.pitch_deg)
	$Heading.text = "—" if reading.heading_deg == null else "%03d°" % (roundi(reading.heading_deg) % 360)
	_throttle = state.controls.throttle
	$Throttle.text = "%d%%" % roundi(_throttle * 100.0)
	var force: float = state.thrust_n
	var unit := "kN"
	if force >= 999950.0:
		unit = "MN"
		force *= 1.0e-6
	elif force == 0.0 or force >= 999.95:
		force *= 0.001
	else:
		unit = "N"
	$Thrust.text = "%.1f" % force
	$ForceUnit.text = unit
	accessibility_name = "Surface speed %s, motion %s, heading %s, pitch %s, throttle %s, thrust %s %s" % [
		$Speed.text, motion, $Heading.text, $Pitch.text, $Throttle.text, $Thrust.text, unit]
	queue_redraw()


func _draw() -> void:
	if reading.is_empty():
		return
	# Recessed readouts on short brackets at the edges of the bezel.
	_housing(Rect2(1, 39, 55, 102))
	_housing(Rect2(184, 39, 55, 102))
	draw_line(Vector2(198, 96), Vector2(230, 96), STEEL)
	_power()
	for band in [[68.0, 11.0, INK], [68.0, 7.0, STEEL], [63.5, 3.5, INK], [71.5, 1.0, SILVER]]:
		draw_arc(CENTER, band[0], 0, TAU, 128, band[2], band[1], true)
	draw_arc(CENTER, 68, -2.9, -1.25, 54, Color("bac7ce"), 2, true)
	draw_arc(CENTER, 68, 0.26, 1.85, 54, Color("293742"), 3, true)
	_attitude()
	_reticle()
	_housing(Rect2(34, 1, 172, 28))
	_housing(Rect2(55, 149, 130, 30))
	_compass()


func _housing(box: Rect2) -> void:
	var w := box.size.x
	var h := box.size.y
	draw_set_transform(box.position)
	var shape := PackedVector2Array([Vector2(6, 0), Vector2(w - 6, 0), Vector2(w, 6),
		Vector2(w, h - 6), Vector2(w - 6, h), Vector2(6, h), Vector2(0, h - 6), Vector2(0, 6)])
	draw_colored_polygon(shape, GLASS)
	shape.append(shape[0])
	draw_polyline(shape, INK, 3, true)
	draw_polyline(shape, STEEL, 1.5, true)
	draw_line(shape[0], shape[1], SILVER, 1, true)
	draw_set_transform(Vector2.ZERO)


func _power() -> void:
	draw_rect(Rect2(16, 64, 13, 50), INK)
	for index in 10:
		var y := 109 - index * 5
		draw_rect(Rect2(17, y, 11, 4), STEEL)
		var fill := clampf(_throttle * 10 - index, 0.0, 1.0) * 4
		if fill > 0:
			draw_rect(Rect2(17, y + 4 - fill, 11, fill), MINT)
	for index in 5:
		var y := 65 + index * 12
		draw_line(Vector2(30, y), Vector2(38 if index % 2 == 0 else 34, y), SILVER)
	var level := 113 - 48 * _throttle
	draw_colored_polygon(PackedVector2Array([Vector2(16, level), Vector2(10, level - 4),
		Vector2(10, level + 4)]), AMBER)


func _attitude() -> void:
	var bank := deg_to_rad(reading.bank_deg)
	draw_set_transform(CENTER, bank)
	# The meridian through the nose has projected height sin(pitch - latitude).
	for latitude in range(-80, 81, 10):
		var delta: float = reading.pitch_deg - latitude
		if latitude == 0 or absf(delta) > 48:
			continue
		var y := RADIUS * sin(deg_to_rad(delta))
		var major := latitude % 30 == 0
		var edge := 20 if major else 10
		for side in [-1, 1]:
			draw_line(Vector2(3 * side, y), Vector2(edge * side, y), Color("f7fbffe0"), 1.35, true)
		if major:
			_pitch_mark(latitude, y, bank)
	# Bank index rotates against a fixed scale.
	draw_colored_polygon(PackedVector2Array([Vector2(0, -50), Vector2(-4, -59), Vector2(4, -59)]), AMBER)
	draw_set_transform(CENTER)
	for degrees in range(-60, 61, 10):
		var axis := Vector2.UP.rotated(deg_to_rad(degrees))
		draw_line(axis * (53 if degrees % 30 == 0 else 57), axis * 61, PAPER, 1.8, true)
	draw_set_transform(Vector2.ZERO)


func _pitch_mark(latitude: int, y: float, bank: float) -> void:
	# Keep the number upright, on whichever side stays clear of the cues.
	for side in [-1, 1]:
		var offset := Vector2(30 * side, y).rotated(bank)
		if absf(offset.y) < 12 or offset.length() > 51 or offset.y < -42:
			continue
		if motion != "still" and (CENTER + offset).distance_to(marker) < 21:
			continue
		draw_set_transform(CENTER + offset.round())
		var start := Vector2(-12, 4)
		var font := get_theme_default_font()
		draw_string_outline(font, start, str(latitude), HORIZONTAL_ALIGNMENT_CENTER, 24, 11, 2, INK)
		draw_string(font, start, str(latitude), HORIZONTAL_ALIGNMENT_CENTER, 24, 11, Color.WHITE)
		draw_set_transform(CENTER, bank)
		break


func _reticle() -> void:
	for side in [-1, 1]:
		var wing := PackedVector2Array([CENTER + Vector2(41 * side, 0), CENTER + Vector2(18 * side, 0),
			CENTER + Vector2(13 * side, 5)])
		draw_polyline(wing, INK, 5, true)
		draw_polyline(wing, AMBER, 2.5, true)
	draw_circle(CENTER, 3.5, INK, true, -1, true)
	draw_circle(CENTER, 2.0, AMBER, true, -1, true)
	if motion == "forward":
		draw_arc(marker, 6, 0, TAU, 32, INK, 4.8, true)
		draw_arc(marker, 6, 0, TAU, 32, MINT, 2.3, true)
		for axis in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP]:
			draw_line(marker + axis * 5, marker + axis * 11, INK, 4, true)
			draw_line(marker + axis * 5, marker + axis * 11, MINT, 2, true)
	elif motion == "rear":
		var cue := PackedVector2Array([marker + Vector2.UP * 10, marker + Vector2.RIGHT * 10,
			marker + Vector2.DOWN * 10, marker + Vector2.LEFT * 10, marker + Vector2.UP * 10])
		draw_colored_polygon(cue.slice(0, 4), INK)
		draw_polyline(cue, INK, 4, true)
		draw_polyline(cue, Color("ff9462"), 2, true)
		for diagonal in [Vector2(3, 3), Vector2(3, -3)]:
			draw_line(marker - diagonal, marker + diagonal, PAPER, 2, true)


func _compass() -> void:
	if reading.heading_deg == null:
		return
	# Heading tape moves in five-degree steps and wraps through north.
	var heading: float = reading.heading_deg
	var first := ceili((heading - 45.0) / 5.0)
	for index in range(first, first + 18):
		var x := CENTER.x + (index * 5 - heading) * 1.25
		draw_line(Vector2(x, 151), Vector2(x, 157 if index % 6 == 0 else 154), SILVER, 1.25, true)
	draw_colored_polygon(PackedVector2Array([Vector2(116, 149), Vector2(124, 149), Vector2(120, 156)]), AMBER)

extends "res://tests/docking_day.gd"
## Measure the paused practice pair in the real console and its four camera views.
const SCALE := {"m": 1.0, "km": 1e3, "Mm": 1e6, "Gm": 1e9, "Tm": 1e12}
var flight


# Record the words from the production draw path offscreen, with the same
# projected faces, rounded baselines and three-pixel horizontal outline.
class Readout:
	extends "res://client/berthing/glass.gd"
	const FACE := Rect2(14, 12, 164, 58)
	var face := []
	var middle := []
	var headings := []

	func _draw() -> void:
		face.clear()
		middle.clear()
		headings.clear()
		super._draw()

	func _word(at: Vector2, text: String, _ink := LIGHT, points := 14, align := 0) -> void:
		if text in ["FACE DISTANCE", "CLOSURE", "LOCKED", "SEPARATING", "BEHIND PORT"]:
			headings.append(text)
			return
		var top := FACE.has_point(at)
		if not top and (eye.mode not in [0, 3] or align != 1):
			return
		var font := get_theme_default_font()
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
		var start := (at - Vector2(width * align * 0.5, 0)).round()
		var ink := Rect2(start - Vector2(3, font.get_ascent(points)),
			Vector2(width + 6, font.get_ascent(points) + font.get_descent(points)))
		var box := FACE if top else _gap_box(eye.state, eye.project(0), eye.project(1))
		var fits := points >= (22 if top else 14) and box.encloses(ink) and Rect2(Vector2.ZERO, size).encloses(box)
		var words := face if top else middle
		words.append({"text": text, "fits": fits})


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("distance." + id, actual, expected)


func _fits(label: Label) -> bool:
	var points := label.get_theme_font_size("font_size")
	var ink := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, points)
	var room := label.size - label.get_theme_stylebox("normal").get_minimum_size()
	return points >= 23 and label.is_visible_in_tree() and root.get_visible_rect().encloses(label.get_global_rect()) \
		and label.get_line_count() == 1 and label.get_visible_line_count() == 1 and ink.x <= room.x and ink.y <= room.y


# Keep the existing near precision. Decode larger labels independently to
# within half the printed place and half a part in a thousand.
func _value(text: String, metres: float) -> bool:
	if absf(metres) < 0.1:
		return text == "%.1f mm" % (metres * 1000.0)
	if absf(metres) < 1.0:
		return text == "%.1f cm" % (metres * 100.0)
	if absf(metres) < 1000.0:
		return text == "%.2f m" % metres
	var fields := text.replace("\u00a0", " ").replace("\u202f", " ").split(" ", false)
	if fields.size() != 2 or not SCALE.has(fields[1]) or not fields[0].is_valid_float():
		return false
	var number := fields[0].to_lower()
	var base := number.get_slice("e", 0)
	var exponent := number.get_slice("e", 1).to_int() if "e" in number else 0
	var decimals := base.get_slice(".", 1).length() if "." in base else 0
	var place: float = pow(10.0, exponent - decimals) * SCALE[fields[1]]
	var shown: float = number.to_float() * SCALE[fields[1]]
	return is_finite(shown) and place > 0.0 and absf(shown - metres) <= 0.5 * minf(place, absf(metres) * 0.001)


func _observe(tag: String, mode: String, banner := "") -> void:
	var pair := line.berthing()
	var s := pair.view()
	var before: Dictionary = app.session.snapshot().duplicate(true)
	if flight.camera_name() != mode:
		await click(PILOT + mode)
	var eye = flight.eye
	var hud := Readout.new()
	hud.eye = eye
	hud.size = eye.size
	hud.position = -hud.size
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud)
	await process_frame
	var labels: Dictionary = flight.ui.labels
	var titles := ["FACE DISTANCE", "CLOSURE"]
	if banner:
		titles.append(banner)
	check(tag + ".camera", [flight.camera_name(), eye.is_visible_in_tree()], [mode, true])
	check(tag + ".titles", [labels.GapTitle.text, hud.headings], ["COMPRESSION" if s.locked else "AXIAL GAP", titles])
	check(tag + ".gap.value", _value(labels.Gap.text, absf(s.gap_m) if s.locked else s.gap_m), true)
	check(tag + ".gap.fit", _fits(labels.Gap) and labels.Gap.get_global_rect().end.x <= labels.Offset.global_position.x, true)
	check(tag + ".side.value", _value(labels.Offset.text, s.lateral_m), true)
	check(tag + ".side.fit", _fits(labels.Offset), true)
	check(tag + ".face.value", hud.face.size() == 1 and _value(hud.face[0].text, s.distance_m), true)
	check(tag + ".face.fit", hud.face.size() == 1 and hud.face[0].fits, true)
	# These positive Exterior pairs span the lens. Chase may instead
	# have the two projected ports too close to show the centre label.
	var show_gap: bool = mode == "Exterior" and s.gap_m >= 0.0
	if mode == "Chase":
		var a: Vector2 = eye.project(0)
		var b: Vector2 = eye.project(1)
		show_gap = hud._edge(a) and hud._edge(b) and a.distance_to(b) > 140 and s.gap_m >= 0.0
	check(tag + ".mid.value", hud.middle.size() == int(show_gap) and (not show_gap or _value(hud.middle[0].text, s.gap_m)), true)
	check(tag + ".mid.fit", hud.middle.size() == int(show_gap) and (not show_gap or hud.middle[0].fits), true)
	hud.free()
	check(tag + ".passive", line.berthing() == pair and flight.pair == pair and flight.reading == s and eye.state == s \
		and app.session.snapshot() == before and not flight.running and deck.rate == 0.0 and not deck.busy(), true)


func _practice(tag: String, fields := {}) -> void:
	if flight:
		await click(PILOT + "Return")
	await click("Range/Flights")
	await click("Range/Report/Rehearse")
	for field in fields:
		await text_in(FORM + field, fields[field])
	await click(FORM + "Confirm")
	flight = app.get_node(ROOT + "Flight")
	var s := line.berthing().view()
	var gap := float(fields.get("Gap", "40"))
	var right := float(fields.get("Right", "1.6"))
	var up := float(fields.get("Up", "-0.8"))
	var side := sqrt(right * right + up * up)
	check(tag + ".fixture", s.primary_name == "Plover" and s.target_name == "Beacon House" and s.mode == "manual" \
		and not s.locked and s.elapsed_s == 0.0 and absf(s.gap_m - gap) < 0.0005 and absf(s.right_m - right) < 0.0005 \
		and absf(s.lateral_m - side) < 0.0005 and absf(s.distance_m - sqrt(gap * gap + side * side)) < 0.0005, true)


func _views(tag: String) -> void:
	for mode in ["Port", "Instruments", "Chase", "Exterior"]:
		await _observe(tag + "." + mode.to_lower(), mode)
	await capture("berth_distance_" + tag)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	check("boot", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	await click("AssemblyFloor/Toolbar/Fly")
	await press(KEY_F3)
	line = app.session.line
	deck = app.panels.Range
	await _practice("ordinary")
	await _views("ordinary")
	await press(KEY_G)
	check("guide", line.berthing().view().mode, "guide")
	await _step("18")
	var joint := line.berthing().view()
	check("joint", line.clock_s == 18.0 and joint.locked and joint.gap_m < 0.0, true)
	await _observe("locked", "Exterior", "LOCKED")
	await click(PILOT + "Release")
	var spring := line.berthing().view()
	check("spring", not spring.locked and spring.gap_m == joint.gap_m and spring.closure_mps < 0.0 and line.clock_s == 18.0, true)
	await _observe("released", "Exterior", "SEPARATING")
	await _practice("close", {"Gap": "-0.0214", "Right": "0.123", "Up": "-0.04"})
	await _observe("close", "Exterior", "BEHIND PORT")
	await _practice("carry", {"Gap": "999999.875", "Right": "999999.375"})
	await _observe("carry", "Exterior")
	check("carry.units", [flight.ui.labels.Gap.text, flight.ui.labels.Offset.text], ["1.000 Mm", "999.999 km"])
	await _practice("negative", {"Gap": "-45000000000"})
	await _observe("negative", "Exterior", "BEHIND PORT")
	await _practice("side", {"Right": "45000000000"})
	await _views("side")
	await _practice("axial", {"Gap": "45000000000"})
	await _views("axial")
	print("DONE ", count)
	quit(1 if failed else 0)

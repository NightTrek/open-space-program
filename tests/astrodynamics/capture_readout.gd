extends SceneTree
## Read the transfer panel's text with the same font in both display modes.
const Palette = preload("res://client/program/palette.gd")
const BAND := Rect2(942, 507, 308, 48) # Below Review and above Inspect event.
var count := 0
var failed := 0


class Trial:
	var solution := {}
	var busy := false

	func working() -> bool:
		return busy


class Readout:
	extends "res://client/atlas/console.gd"
	var words := []
	var summary := []

	func _init() -> void:
		# An offscreen console never runs _ready. Own its prebuilt controls.
		for control in [_picker, _event, _ruler, _transfer_clock, _elements]:
			add_child(control)

	func _text(x: float, y: float, copy: String, px := 14, color := UI.TEXT, width := -1.0, right := false) -> void:
		if y <= 451:
			if right:
				summary.append(copy)
			return
		var font := ThemeDB.fallback_font
		var length := font.get_string_size(copy, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var left := x + width - length if right else x
		var box := Rect2(left, y - font.get_ascent(px), length, font.get_height(px))
		words.append({"text": copy, "box": box, "baseline": y, "right": right, "color": color,
			"fits": width < 0 or length <= width})


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	count += 1
	failed += int(not ok)
	print("CASE ", JSON.stringify({"id": "CAPTURE." + id, "ok": ok, "actual": actual, "expected": expected}))


func _fits(words: Array) -> bool:
	for i in words.size():
		var word: Dictionary = words[i]
		if not word.fits or not BAND.encloses(word.box):
			return false
		for j in i:
			if word.box.intersects(words[j].box):
				return false
	if words.size() == 1:
		return true
	return words.size() == 4 and words[0].baseline == words[1].baseline and words[2].baseline == words[3].baseline \
		and words[0].baseline < words[2].baseline and words[0].box.position.x == words[2].box.position.x \
		and words[1].box.end.x == words[3].box.end.x


func _case(panel: Readout, tag: String, distance: float, speed: float, metres: String, rate: String,
		finite := false, converged := true) -> void:
	var busy := tag == "busy"
	var trial := Trial.new()
	trial.busy = busy
	trial.solution = {"finite": finite, "converged": converged, "distance_m": distance, "speed_mps": speed,
		"required_mps": 2004.74, "available_mps": 3710.43, "fuel_kg": 1948.54, "periapsis_m": 120000.0}
	if tag == "compare":
		trial.solution.revision = "1"
	var before := trial.solution.duplicate(true)
	panel.atlas = trial
	panel.words.clear()
	panel.summary.clear()
	panel._transfer_view()
	var words := panel.words
	var expected := ["Max altitude error" if finite else "Altitude error", metres,
		"Velocity error" if finite else "Speed error", rate]
	if busy:
		expected = ["Rehearsing on a copy of the ship…"]
	check(tag + ".readings", words.map(func(w): return w.text), expected)
	check(tag + ".fit", _fits(words), true)
	var values := words.filter(func(w): return busy or w.right)
	var tint := Palette.SUN if finite and not converged else Palette.TEXT
	check(tag + ".emphasis", values.map(func(w): return w.color.to_html()),
		[Palette.SUB.to_html()] if busy else [tint.to_html(), tint.to_html()])
	check(tag + ".summary", panel.summary, ["2004.74 m/s", "3710.43 m/s", "1948.54 kg", "120.00 km"])
	check(tag + ".unchanged", trial.solution, before)


func _initialize() -> void:
	var panel := Readout.new()
	_case(panel, "estimate", 2.3e-8, 4.5e-12, "<1 mm", "<0.001 m/s")
	_case(panel, "zero", 0.0, 0.0, "0.00 m", "0.000 m/s")
	_case(panel, "below", 0.0009999, 0.001, "<1 mm", "0.001 m/s")
	_case(panel, "threshold", 0.001, 0.0009999, "0.1 cm", "<0.001 m/s")
	_case(panel, "compare", 0.034, 0.0, "3.4 cm", "0.000 m/s")
	_case(panel, "rehearsed", 35.4, 0.0051, "35.40 m", "0.005 m/s", true)
	_case(panel, "miss", 12340.0, 12.3457, "12.34 km", "12.346 m/s", true, false)
	_case(panel, "busy", 0.01, 0.1, "", "")
	panel.free()
	print("DONE ", count)
	quit(1 if failed else 0)

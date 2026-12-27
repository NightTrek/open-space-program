extends SceneTree
## Run from the project root with godot --headless -s tests/aeronautics/tape_units.gd.
var checks := 0
var failures := 0


class Instrument extends "res://client/aeronautics/director.gd":
	# Record what the actual tape draws, including the three-pixel outline.
	var labels := {}
	var measured := {}
	var overflow := []

	func _text(at: Vector2, value: String, hue := UI.TEXT, points := 13) -> void:
		super(at, value, hue, points)
		labels[at] = value
		var readout := at.y == 176.0 and at.x in [41.0, 523.0]
		if readout or at.x in [36.0, 528.0]:
			var font := get_theme_default_font()
			var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
			measured[at.x] = true
			# Half-width to the readout edge or to the nearest major tick.
			if width <= 0 or ceilf(width / 2.0) + 3 > (35 if readout else 25):
				overflow.append(value)


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	checks += 1
	failures += int(not ok)
	print("CASE ", JSON.stringify({"id": "TAPE." + id, "ok": ok, "actual": actual, "expected": expected}))


func _initialize() -> void:
	call_deferred("_exercise")


func _exercise() -> void:
	for example in [
		["approach", 48.0, 101.8, "48.0", "101.8", 40, 80],
		["below", 999.9, 999.9, "999.9", "999.9", 990, 980],
		["boundary", 1000.0, 1000.0, "1000.0", "1000.0", 990, 980],
		["ascent", 482.9, 11120.4, "482.9", "11120.4", 470, 11100],
		["orbit", 3703.272, 150000.0, "3703.3", "150000.0", 3690, 149980],
		["negative", 0.0, -1000.5, "0.0", "-1000.5", 10, -1020],
	]:
		var tag: String = example[0]
		var speed: float = example[1]
		var altitude: float = example[2]
		var display := Instrument.new()
		var reading := {"airspeed_mps": speed, "altitude_m": altitude, "ground_mps": 47.9,
			"climb_mps": -2.7, "guidance": {}, "trial": {"airspeed_mps": 48.0, "altitude_m": 150.0},
			"status": "Cruise", "bank": 0.0, "bank_deg": 0.0, "pitch": 0.0, "beta_deg": 0.0}
		display._r = reading.duplicate(true)
		root.add_child(display)
		await process_frame
		await process_frame
		var labels := display.labels
		check(tag + ".headings", [labels.get(Vector2(41, 20)), labels.get(Vector2(523, 20))],
			["TAS   m/s", "ALT   m"])
		check(tag + ".tas", labels.get(Vector2(41, 176)), example[3])
		check(tag + ".alt", labels.get(Vector2(523, 176)), example[4])
		# Major tick labels at 26 pixels per 5 m/s or 10 m.
		var left := Vector2(36, 176 + (speed - example[5]) * 5.2)
		var right := Vector2(528, 176 + (altitude - example[6]) * 2.6)
		check(tag + ".speed_scale", labels.get(left), str(example[5]))
		check(tag + ".altitude_scale", labels.get(right), str(example[6]))
		check(tag + ".measured", display.measured.size(), 4)
		check(tag + ".fit", display.overflow, [])
		check(tag + ".other", [labels.get(Vector2(41, 332)), labels.get(Vector2(523, 332))],
			["GS 47.9", "-2.7 m/s"])
		check(tag + ".read_only", display._r == reading, true)
		display.queue_free()
	print("DONE ", checks)
	quit(1 if failures else 0)

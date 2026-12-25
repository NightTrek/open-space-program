extends SceneTree
## Shared numeric assertions, reporting independent values in the flight suite format.
const F = preload("res://core/rigid/frame.gd")
var count := 0
var failed := false


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok := false
	if F.number(actual) and F.number(expected):
		ok = absf(float(actual) - expected) <= tolerance
	elif typeof(actual) == typeof(expected):
		ok = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "DESCENT." + id, "actual": actual, "expected": expected,
		"tolerance": tolerance, "ok": ok}))


func finish() -> void:
	print("DONE ", count)
	quit(1 if failed else 0)

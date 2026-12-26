extends SceneTree
## The generated articles and nearest-rank report must be reproducible without a display.
const Traffic = preload("res://tools/benchmarks/chart/traffic.gd")
var failures := 0
var checks := 0


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	checks += 1
	failures += int(not ok)
	print("CASE ", JSON.stringify({"id": "CHART." + id, "ok": ok, "actual": actual, "expected": expected}))


func _initialize() -> void:
	for group in ["sparse", "clustered", "offscreen"]:
		var ships := Traffic.build(group)
		check(group + ".size", ships.size(), 4 if group == "sparse" else 24)
		var repeat := Traffic.build(group)
		var labels := {}
		var positions := {}
		for i in ships.size():
			labels[ships[i].state.name] = true
			positions[ships[i].state.position_m] = true
			check(group + ".repeat.%d" % i, ships[i].state == repeat[i].state, true)
		check(group + ".unique_labels", labels.size(), ships.size())
		check(group + ".unique_positions", positions.size(), ships.size())
	var samples := [4, 1, 3, 2]
	check("nearest_rank", Traffic.summary(samples), {"p50": 2, "p95": 4, "p99": 4, "max": 4})
	check("sample_order", samples, [4, 1, 3, 2])
	check("tails", Traffic.summary(range(100)), {"p50": 49, "p95": 94, "p99": 98, "max": 99})
	# One-based samples make the expected ranks visible, including the default 120 frames.
	check("smoke", Traffic.summary(range(1, 9)), {"p50": 4, "p95": 8, "p99": 8, "max": 8})
	check("rank_60", Traffic.summary(range(1, 61)), {"p50": 30, "p95": 57, "p99": 60, "max": 60})
	check("rank_120", Traffic.summary(range(1, 121)), {"p50": 60, "p95": 114, "p99": 119, "max": 120})
	check("rank_240", Traffic.summary(range(1, 241)), {"p50": 120, "p95": 228, "p99": 238, "max": 240})
	print("DONE ", checks)
	quit(1 if failures else 0)

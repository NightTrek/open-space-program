extends "res://tools/benchmarks/fleet/check.gd"
## run.py provides isolated profiles, validated sizes and the source revision.
const Checkpoint = preload("res://client/flightline/checkpoint.gd")
const SWITCHES := 1024


func memory() -> Dictionary:
	var usage := OS.get_static_memory_usage()
	var result := {"godot_static": usage if usage > 0 else null, "rss": null}
	if OS.get_name() == "Linux":
		var status := FileAccess.open("/proc/self/status", FileAccess.READ)
		while status and not status.eof_reached():
			var row := status.get_line()
			if row.begins_with("VmRSS:"):
				var kib := row.get_slice(":", 1).strip_edges().get_slice(" ", 0).to_int()
				if kib > 0:
					result.rss = kib * 1024
				break
	return result


func step(line: Line, elapsed: Array) -> bool:
	var start := Time.get_ticks_usec()
	var ok := line.advance(1.0 / HZ)
	elapsed.append(Time.get_ticks_usec() - start)
	if not ok:
		printerr(line.reason)
	return ok


func both(a: Line, b: Line, times: Dictionary, order: int) -> bool:
	# Alternate which selection gets the first timed call.
	if order % 2 == 0:
		return step(a, times.first) and step(b, times.last)
	return step(b, times.last) and step(a, times.first)


func sample(count: int, trial: int, ticks: int, path: String) -> Dictionary:
	var times := {"first": [], "last": [], "resumed": []}
	var before := memory()
	var start := Time.get_ticks_usec()
	var first := build(count)
	times.setup = Time.get_ticks_usec() - start
	if not first:
		return {}
	var single := memory()
	var a := first.line
	if not a.select(count - 1):
		return {}
	start = Time.get_ticks_usec()
	for i in SWITCHES:
		if not a.select(0 if i % 2 == 0 else count - 1):
			return {}
	times.selection_batch = Time.get_ticks_usec() - start
	if a.current().id != count or not a.select(0):
		return {}
	var last := build(count)
	if not last or not last.line.select(count - 1):
		return {}
	var b := last.line
	if not same(a, b, count, 0):
		return {}
	for t in ticks:
		if not both(a, b, times, t + trial) or not same(a, b, count, t + 1):
			return {}
		if t == 0 and not witnesses(a):
			printerr("Expected powered, pad and coasting flights at tick 1")
			return {}
	start = Time.get_ticks_usec()
	var snapshot := first.snapshot()
	times.snapshot = Time.get_ticks_usec() - start
	start = Time.get_ticks_usec()
	var saved := Checkpoint.write(path, first)
	times.save = Time.get_ticks_usec() - start
	if not saved:
		printerr("Cannot save the disposable checkpoint.")
		return {}
	start = Time.get_ticks_usec()
	var resumed := Workshop.new()
	var loaded := Checkpoint.read(path, resumed)
	times.resume = Time.get_ticks_usec() - start
	if not loaded or resumed.snapshot() != snapshot or not same(a, resumed.line, count, ticks, true):
		printerr("Checkpoint mismatch at tick ", ticks)
		return {}
	for t in ticks:
		if not both(a, b, times, ticks + t + trial) or not step(resumed.line, times.resumed):
			return {}
		if not same(a, b, count, ticks + t + 1) or not same(a, resumed.line, count, ticks + t + 1, true):
			return {}
	var final := first.snapshot()
	var wire = Checkpoint.Local.Wire.encode(final)
	if not wire or final != resumed.snapshot():
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	return {"flights": count, "sample": trial, "tick": ticks * 2, "selected_ids": [1, count],
		"switches": SWITCHES, "us": times, "before_bytes": before, "single_roster_bytes": single,
		"checkpoint_bytes": file.get_length(), "final_sha256": JSON.stringify(wire).sha256_text()}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var home := OS.get_environment("FLEET_PROFILE")
	if args.size() < 3 or home.is_empty() or home != OS.get_environment("HOME") or DisplayServer.get_name() != "headless":
		printerr("Use tools/benchmarks/fleet/run.py with a fresh profile.")
		quit(2)
		return
	var samples := args[0].to_int()
	var ticks := args[1].to_int()
	print("ENGINE ", JSON.stringify({"godot": Engine.get_version_info().string,
		"engine_revision": Engine.get_version_info()["hash"], "cpu": OS.get_processor_name(),
		"logical_cpus": OS.get_processor_count(), "physical_bytes": OS.get_memory_info().get("physical", -1)}))
	var total := 0
	for index in range(2, args.size()):
		var count := args[index].to_int()
		for trial in samples:
			var path := home.path_join("fleet-%d.workshop" % total)
			if FileAccess.file_exists(path) or FileAccess.file_exists(path + ".tmp"):
				quit(2)
				return
			var result := sample(count, trial + 1, ticks, path)
			if result.is_empty():
				printerr("FAILED ", count, " flights sample ", trial + 1)
				quit(1)
				return
			print("SAMPLE ", JSON.stringify(result))
			total += 1
	print("DONE ", total)
	quit()

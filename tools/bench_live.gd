extends SceneTree
## Optional live solver measurements. Use the same engine for comparisons.
## godot --headless -s tools/bench_live.gd -- --thread-time spire/launch/100 64/air/20
const Trial := preload("res://tests/rigid/live_case.gd")
const Placement := preload("res://core/drafting/placement.gd")
var _cpu := false


func _clock_ns() -> int:
	if not _cpu:
		return Time.get_ticks_usec() * 1000
	var file := FileAccess.open("/proc/thread-self/schedstat", FileAccess.READ)
	if not file:
		return -1
	var field := file.get_line().get_slice(" ", 0)
	return field.to_int() if field.is_valid_int() else -1


func _fly(spec: String) -> bool:
	var args := spec.split("/")
	if args.size() != 3 or not args[2].is_valid_int() or not args[1] in Trial.MODES:
		return false
	# A complete interval requires four ticks representable on the
	# existing signed 64-bit clock. Check before parsing pasted counts.
	var last := str(0x7fffffffffffffff >> 2)
	if args[2].length() > last.length() or (args[2].length() == last.length() and args[2] > last):
		return false
	var design := {}
	if args[0].is_valid_int():
		if args[0].to_float() < 1 or args[0].to_float() > Placement.ARRAY_SIZE:
			return false
		design = Trial.module(args[0].to_int())
	else:
		design = Trial.Cases.example(args[0])
	var frames := args[2].to_int()
	if not design or frames <= 0 or str(frames) != args[2]:
		return false
	var trial := Trial.new()
	if not trial.start(design, args[1]):
		return false
	var elapsed := 0
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(trial.sample())
	# A fractional tick spans the checkpoint and stays pending after it.
	if not trial.bodies[0].advance(0.375 / 120.0, trial.event):
		return false
	for i in frames:
		if i == (frames >> 1):
			if not trial.restore():
				return false
			if trial.mode == "stage" and not trial.split():
				return false
			digest.update(trial.sample())
		var start := _clock_ns()
		if not trial.advance(i):
			return false
		elapsed += _clock_ns() - start
		digest.update(trial.sample())
	var spent := 0.0
	for body in trial.bodies:
		if body.state.tick != 4 * frames or body.state.partial_tick != 0.375:
			return false
		spent += body.state.burned_kg
	print("LIVE ", JSON.stringify({"scenario": spec, "parts": design.parts.size(), "pieces": trial.bodies.size(),
		"ms_per_frame": elapsed / (1e6 * frames), "fuel_kg": spent, "events": trial.events}, "", true, true))
	print("TRACE ", spec, " ", digest.finish().hex_encode())
	return true


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if "--thread-time" in args:
		_cpu = true
		args.remove_at(args.find("--thread-time"))
	if _clock_ns() < 0:
		printerr("Linux thread timing unavailable. Omit --thread-time for wall time.")
		quit(1)
		return
	if args.is_empty():
		args.append("spire/launch/60")
	print("CLOCK ", "thread" if _cpu else "wall")
	for arg in args:
		if not _fly(arg):
			printerr("Cannot run ", arg, ". Choose an example or engine pair count, flight mode and frame count.")
			quit(1)
			return
	print("DONE ", args.size())
	quit()

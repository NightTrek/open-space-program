extends SceneTree
## Optional local comparison. Arguments are counts of saved engine pairs and
## optional twists in radians. A large ring retains every tank on each motor.
## godot --headless -s tools/bench_assembly.gd -- --thread-time 4 128 128/0.21
const Trial := preload("res://tests/rigid/module_case.gd")
const Placement := preload("res://core/drafting/placement.gd")
var _thread_time := false
var _tag := ""
var _before: int
var _memory: int


func _clock_ns() -> int:
	if not _thread_time:
		return Time.get_ticks_usec() * 1000
	var file := FileAccess.open("/proc/thread-self/schedstat", FileAccess.READ)
	if not file:
		return -1
	var field := file.get_line().get_slice(" ", 0)
	return field.to_int() if field.is_valid_int() else -1


func _start() -> void:
	_memory = OS.get_static_memory_usage()
	_before = _clock_ns()


func _finish(phase: String) -> void:
	var duration := _clock_ns() - _before
	print("TIME ", JSON.stringify([_tag, phase, duration, OS.get_static_memory_usage() - _memory]))


func _sample(label: String, value: Variant) -> void:
	var hash_state := HashingContext.new()
	hash_state.start(HashingContext.HASH_SHA256)
	var bytes := var_to_bytes(value)
	hash_state.update(bytes)
	print("TRACE ", _tag, " ", label, " ", bytes.size(), " ", hash_state.finish().hex_encode())


func _run(spec: String) -> bool:
	var args := spec.split("/")
	if args.size() > 2 or not args[0].is_valid_int() or (args.size() == 2 and not args[1].is_valid_float()):
		return false
	# Reject a count that cannot fit a Godot array before integer conversion.
	if args[0].to_float() < 1 or args[0].to_float() > Placement.ARRAY_SIZE:
		return false
	var pairs := args[0].to_int()
	var radians := args[1].to_float() if args.size() == 2 else 0.0
	if not is_finite(Vector3(radians, 0, 0).x):
		return false
	_tag = str(pairs) + "-" + str(radians)
	var trial := Trial.new()
	trial.started.connect(_start)
	trial.finished.connect(_finish)
	trial.sampled.connect(_sample)
	return trial.run(pairs, radians)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if "--thread-time" in args:
		_thread_time = true
		args.remove_at(args.find("--thread-time"))
	if _clock_ns() < 0:
		printerr("Linux thread timing unavailable. Omit --thread-time for wall time.")
		quit(1)
		return
	if args.is_empty():
		args.append("4")
	print("CLOCK ", "thread" if _thread_time else "wall")
	Trial.Workshop.new()
	for arg in args:
		if not _run(arg):
			printerr("Unable to fly the specified assembly. Expected a positive count or count/radians.")
			quit(1)
			return
	print("DONE ", args.size())
	quit()

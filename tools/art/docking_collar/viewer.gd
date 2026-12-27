extends SceneTree
const Board := preload("res://tools/art/docking_collar/board.gd")
const SHOTS := ["register", "approach", "contact", "engage", "locked", "release", "separate", "exterior"]
var board: Board


func _initialize() -> void:
	call_deferred("_start")


func _reject(message: String) -> void:
	printerr("FAIL ", message)
	quit(1)


func _show(i: int) -> void:
	var step := 3 if i == 7 else maxi(i - 1, 0)
	board.place(Board.STEPS[step], i != 7, i == 0)


func _start() -> void:
	var args := OS.get_cmdline_user_args()
	board = Board.new()
	root.add_child(board)
	await process_frame
	if args == PackedStringArray(["--smoke"]):
		var initial := board.camera.transform
		for i in SHOTS.size():
			_show(i)
			await process_frame
			if board.model.dogs.size() != (6 if board.cut else 8):
				return _reject("Wrong number of shoes")
		for i in 360:
			board.angle = sin(i * 0.02) * 80
			board.bearing = i * 0.2
			board._aim()
		board.reset_view()
		if board.camera.transform != initial:
			return _reject("Camera reset drifted after orbit")
		print("DONE ", SHOTS.size(), " viewer states")
		quit()
		return
	if DisplayServer.get_name() == "headless":
		return _reject("Use --smoke or check.gd without a display.")
	if args.is_empty():
		return
	if args.size() != 2 or args[0] != "--dump" or not args[1].is_absolute_path():
		return _reject("Expected --dump ABSOLUTE_DIRECTORY")
	var directory := args[1].simplify_path()
	var project := ProjectSettings.globalize_path("res://").simplify_path()
	if (directory + "/").begins_with(project):
		return _reject("Use an output directory outside the project.")
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		return _reject("Cannot create the output directory.")
	for shot in SHOTS + ["cost"]:
		var suffix := ".json" if shot == "cost" else ".png"
		if FileAccess.file_exists(directory.path_join(shot + suffix)):
			return _reject("Choose a fresh output directory.")
	await _dump(directory)


func _dump(directory: String) -> void:
	board.measuring = true
	var report := {"engine": Engine.get_version_info().string,
		"renderer": RenderingServer.get_current_rendering_method(),
		"adapter": RenderingServer.get_video_adapter_name(), "cpu": OS.get_processor_name(),
		"viewport_px": [1280, 800], "samples": []}
	for i in SHOTS.size():
		_show(i)
		for warm in 3:
			await RenderingServer.frame_post_draw
		var costs := []
		for sample in 7:
			var before := Time.get_ticks_usec()
			await RenderingServer.frame_post_draw
			costs.append((Time.get_ticks_usec() - before) * 0.001)
		var metadata := {"shot": SHOTS[i], "frame_interval_ms": costs,
			"draws": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)}
		report.samples.append(metadata)
		var image := root.get_texture().get_image()
		if image.get_size() != Vector2i(1280,800) or image.save_png(directory.path_join(SHOTS[i] + ".png")) != OK:
			return _reject("Expected native 1280 × 800 output for " + SHOTS[i])
		print("STILL ", JSON.stringify(metadata))
	var file := FileAccess.open(directory.path_join("cost.json"), FileAccess.WRITE)
	if not file:
		return _reject("Cannot write cost.json")
	file.store_string(JSON.stringify(report, "  "))
	file.close()
	print("DONE ", SHOTS.size(), " native stills")
	quit()

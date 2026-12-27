extends SceneTree
## Interactive stage, or one post-draw PNG per view in an external directory.
const Studio := preload("res://tools/art/landing_gear/studio.gd")


func _initialize() -> void:
	_start.call_deferred()


func _tap(code: Key) -> void:
	for down: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = down
		root.push_input(key, true)


func _smoke(studio: Studio) -> String:
	for i in Studio.VIEWS.size():
		_tap(KEY_1+i)
		if studio.view != i or studio.captions == (i == 6):
			return Studio.VIEWS[i]
	_tap(KEY_1)
	_tap(KEY_UP)
	_tap(KEY_RIGHT)
	_tap(KEY_H)
	if not is_equal_approx(studio.stroke,0.01) or studio.steer != 2 or studio.captions:
		return "stroke, steering or labels"
	var before := studio.camera.basis
	var span := studio.camera.size
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.relative = Vector2(16,8)
	root.push_input(motion,true)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	root.push_input(wheel,true)
	if studio.camera.basis == before or studio.camera.size >= span:
		return "orbit or zoom"
	_tap(KEY_SPACE)
	studio._process(2.0)
	if not is_equal_approx(studio.stroke,0.08) or not is_equal_approx(studio.steer,24.0):
		return "loaded turn"
	studio._process(5.0)
	if studio.stroke or studio.steer or not is_equal_approx(studio.fold,45.0):
		return "unloaded fold"
	_tap(KEY_SPACE)
	return "stopping" if studio.playing else "ok"


func _start() -> void:
	var args := OS.get_cmdline_user_args()
	var studio := Studio.new()
	root.size = Vector2i(1280,800)
	root.msaa_3d = Viewport.MSAA_4X
	root.add_child(studio)
	if args.is_empty() and DisplayServer.get_name() != "headless":
		return
	if args == PackedStringArray(["--smoke"]):
		await process_frame
		var result := _smoke(studio)
		print("VIEWER ", result)
		quit(0 if result == "ok" else 1)
		return
	if args.size() != 2 or args[0] != "--dump" or not args[1].is_absolute_path() \
			or DisplayServer.get_name() == "headless":
		printerr("Use a display and --dump with a new absolute output directory.")
		quit(1)
		return
	var directory := args[1].simplify_path()
	var project := ProjectSettings.globalize_path("res://").trim_suffix("/")
	if directory == project or directory.begins_with(project + "/") \
			or DirAccess.make_dir_recursive_absolute(directory) != OK:
		printerr("Choose a writable directory outside the project.")
		quit(1)
		return
	for i in Studio.VIEWS.size():
		studio.preset(i)
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var file := directory.path_join(Studio.VIEWS[i] + ".png")
		if not image or image.get_size() != Vector2i(1280,800) or FileAccess.file_exists(file) \
				or image.save_png(file) != OK:
			printerr("Could not capture ", file)
			quit(1)
			return
		print("CAPTURE ", Studio.VIEWS[i])
	quit()

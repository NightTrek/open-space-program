extends SceneTree
## Run from the project root on a display. No external models or images are loaded.
const Rack = preload("res://tools/art/finish_lab/rack.gd")
const Sheet = preload("res://tools/art/finish_lab/sheet.gd")
const OUT := "res://tools/art/finish_lab/reports/"
const FULL := Vector2i(832, 240)
# XYZ points toward the source. RGB is sRGB hex, then Godot's energy multiplier.
const LIGHTS := {
	"workshop": {"ambient": "c0d0e7", "energy": 0.42, "reflection": ["aecadb", "92a4b0", "293744"], "sources": [
		[0.45, 0.65, 0.80, "ffe4bf", 0.88], [-0.9, 0.15, 0.30, "84caff", 0.55]]},
	"sunlight": {"ambient": "8bb7e3", "energy": 0.22, "reflection": ["101422", "43596b", "7ca0bd"], "sources": [
		[0.60, 0.35, 0.88, "fff4df", 1.18]]},
	"shadow": {"ambient": "8ba6c8", "energy": 0.23, "reflection": ["0b1321", "19354a", "456688"], "sources": [
		[0.75, -0.65, 0.24, "81bbee", 0.32]]},
}
var pairs := []
var frames := []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("Capture needs a display. Run test.gd for headless pixel checks.")
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(OUT) != OK:
		quit(1)
		return
	for rig in LIGHTS:
		for angle in [0, 68]:
			if not await _pair(rig, angle, false):
				quit(1)
				return
	if not await _pair("workshop", 0, true):
		quit(1)
		return
	var sheet := Sheet.new()
	root.add_child(sheet)
	sheet.layout(pairs)
	await RenderingServer.frame_post_draw
	if sheet.get_texture().get_image().save_png(OUT + "comparison.png") != OK:
		quit(1)
		return
	var report := {"engine": Engine.get_version_info().string,
		"renderer": RenderingServer.get_current_rendering_method(),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"camera": {"projection": "orthographic", "height_m": Rack.HEIGHT, "position_m": [0, 0, 5],
			"look": [0, 0, -1], "exposure": 1.0, "tonemap": "linear"},
		"color": "sRGB vertex RGB and PNG, linear relative luminance",
		"light_xyz_rgb_energy": LIGHTS, "estimated_settings": Rack.COVERS,
		"gray_linear": Rack.NEUTRALS, "frames": frames}
	var file := FileAccess.open(OUT + "metrics.json", FileAccess.WRITE)
	if not file:
		quit(1)
		return
	file.store_string(JSON.stringify(report, "  ") + "\n")
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	print("Captured ", frames.size(), " frames under tools/art/finish_lab/reports")
	quit(0 if ok else 1)


func _pair(rig: String, angle: int, low: bool) -> bool:
	var view := SubViewport.new()
	view.size = FULL / 4 if low else FULL
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_DISABLED if low else Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var rack := Rack.new()
	view.add_child(rack)
	rack.build(LIGHTS[rig], angle, low)
	var tag := "%s-%d%s" % [rig, angle, "-low" if low else ""]
	var images := []
	for mode in ["flight", "estimate"]:
		rack.use_estimates(mode == "estimate")
		for warm in 3:
			await RenderingServer.frame_post_draw
		var image := view.get_texture().get_image()
		if not image or image.get_size() != view.size:
			push_error("Missing pixels for " + tag)
			return false
		var data := rack.measure(image)
		var file := "%s-%s.png" % [tag, mode]
		if not data or image.save_png(OUT + file) != OK:
			push_error("Could not measure and save " + file)
			return false
		var visible := Viewport.RENDER_INFO_TYPE_VISIBLE
		data.merge({"file": file, "rig": rig, "angle_deg": angle, "mode": mode,
			"size_px": [view.size.x, view.size.y], "msaa": 0 if low else 4,
			"draw_calls": view.get_render_info(visible, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
			"primitives": view.get_render_info(visible, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)})
		frames.append(data)
		images.append(image)
		print(file, "    calls ", data.draw_calls, "    primitives ", data.primitives)
	if images[0].get_data() == images[1].get_data():
		push_error("Identical alternatives for " + tag)
		return false
	pairs.append({"rig": rig, "angle": angle, "low": low, "images": images})
	view.queue_free()
	return true

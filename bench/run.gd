extends SceneTree

const Berth = preload("res://bench/berth.gd")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var result := {
		"workload": Berth.VERSION, "engine": Engine.get_version_info().string,
		"os": OS.get_name(), "cpu": OS.get_processor_name(),
		"ram_bytes": OS.get_memory_info().get("physical", 0),
		"display": DisplayServer.get_name(), "status": "unsupported",
	}
	if DisplayServer.get_name() == "headless":
		result["reason"] = "No rendered frames on headless driver"
		print("BENCH ", JSON.stringify(result))
		quit(0)
		return
	var short := "--smoke" in OS.get_cmdline_user_args()
	var warm := 0.5 if short else 30.0
	var duration := 2.0 if short else 180.0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var scene := Berth.new()
	root.add_child(scene)
	for phase in [warm, duration]:
		var start := Time.get_ticks_usec()
		var previous := start
		var samples := []
		while previous - start < phase * 1e6:
			scene.pose((previous - start) / (phase * 1e6))
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			samples.append((now - previous) / 1000.0)
			previous = now
		if phase == warm:
			continue
		result.merge({
			"adapter": RenderingServer.get_video_adapter_name(),
			"driver": RenderingServer.get_current_rendering_driver_name(),
			"renderer": RenderingServer.get_current_rendering_method(),
			"resolution": [root.size.x, root.size.y], "warmup_s": warm,
			"duration_s": duration, "frame_ms": samples,
			"p50_ms": Berth.percentile(samples, 0.5),
			"p95_ms": Berth.percentile(samples, 0.95),
			"p99_ms": Berth.percentile(samples, 0.99),
			"max_ms": samples.max(), "vsync_mode": DisplayServer.window_get_vsync_mode()
		})
	result.status = "smoke" if short else "measured"
	print("BENCH ", JSON.stringify(result))
	quit()

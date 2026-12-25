extends SceneTree
# Port-centred geometry and the chaser's boresight use different frames.
const Art = preload("res://client/station/view.gd")
const Vehicle = preload("res://core/flight/vehicle.gd")
const Yard = preload("res://core/yard/yard.gd")

var count := 0
var failed := false
var art: Art


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "LOOM." + id, "ok": ok, "expected": expected,
		"actual": actual, "tolerance": 0.0}))


func _initialize() -> void:
	journey.call_deferred()


func journey() -> void:
	var ship := Vehicle.new()
	ship.configure(Yard.default_design())
	ship.state.stage = 1
	var station := Vehicle.new()
	station.configure({"name": "Loom", "stages": [], "payload_kg": 100000})
	station.state.altitude_m = 200000
	station.state.angle_rad = 0.75
	var telemetry := {"axial_m": 994.0, "lateral_m": 0.0, "range_m": 994.0, "axis_error_deg": 0.0,
			"mode": "guide", "dwell_ticks": 0, "locked": false, "side": 1.0, "relative_mps": 2.0}
	var original := telemetry.duplicate(true)
	art = Art.new()
	art.present(telemetry, ship.state, station.state)
	root.add_child(art)
	await process_frame
	check("kilometre", art.port_center.distance_to(Art.NOSE) < 0.01, true)
	check("read_only", telemetry, original)
	check("axial", art.target.position.z, -994.0)
	check("chaser_hidden", art.chaser.visible, false)
	check("default_target", art.loom.visible, true)
	await capture("inbound")
	var far_zoom := art.optical
	var incoming := ship.state.duplicate(true)
	var destination := station.state.duplicate(true)
	telemetry.merge({"lateral_m": 2.45, "axial_m": 41.0}, true)
	art.present(telemetry, ship.state, station.state)
	check("zoom", art.optical < far_zoom, true)
	check("radial_direction", art.port_center.y > Art.NOSE.y, true)
	var expected := 0.5 * Art.CANVAS.y / tan(deg_to_rad(art.camera.fov) * 0.5)
	expected *= 2.45 / (41.0 + Art.LENS_M)
	check("pinhole", absf(art.port_center.y - Art.NOSE.y - expected) < 0.01, true)
	await capture("closing")
	telemetry.lateral_m = -2.45
	art.present(telemetry, ship.state, station.state)
	check("below", art.port_center.y < Art.NOSE.y, true)
	telemetry.axis_error_deg = 4.0
	art.present(telemetry, ship.state, station.state)
	check("attitude", art.port_center.y > Art.NOSE.y, true)
	telemetry.axis_error_deg = 42.0
	art.present(telemetry, ship.state, station.state)
	check("edge_cue", art.port_visible, false)
	telemetry.merge({"axial_m": -11.0, "lateral_m": 2.0, "missed": true, "axis_error_deg": 0.0}, true)
	art.present(telemetry, ship.state, station.state)
	check("behind", art.port_visible, false)
	telemetry.merge({"axial_m": 0.21, "lateral_m": 0.08, "missed": false, "mode": "capture",
		"dwell_ticks": 120, "relative_mps": 0.05}, true)
	art.present(telemetry, ship.state, station.state)
	check("dwell", art._capture and not art.chaser.visible, true)
	check("close_offset", art.port_center.y - Art.NOSE.y > 10, true)
	await capture("capture")
	telemetry.merge({"axial_m": 0.1, "lateral_m": 0.01, "mode": "locked", "dwell_ticks": 240,
		"relative_mps": 0.0, "locked": true}, true)
	art.present(telemetry, ship.state, station.state)
	check("exterior", art.chaser.visible and art.port_visible, true)
	check("staging", art.chaser.has_node("Stage2") and not art.chaser.has_node("Stage1"), true)
	check("observational", ship.state == incoming and station.state == destination, true)
	await capture("locked")
	var other := Vehicle.new()
	other.configure(Yard.preset(1))
	other.state.stage = 2
	other.state.altitude_m = 200000
	art.present(telemetry, ship.state, other.state)
	check("peer", art.peer.visible and not art.loom.visible, true)
	check("peer_stage", art.peer.has_node("Stage3") and not art.peer.has_node("Stage2"), true)
	await capture("paired")
	art.present(original, ship.state, other.state)
	check("undock", not art.chaser.visible and art.port_visible, true)
	art.present(original, ship.state, station.state)
	check("reacquire", art.loom.visible and not art.peer.visible, true)
	other.state.design.name = "Loom"
	art.present(original, ship.state, other.state)
	check("renamed_ship", art.peer.visible, true)
	station.state.design.station_id = "loom"
	station.state.design.name = "Renamed"
	art.present(original, ship.state, station.state)
	check("station_id", art.loom.visible, true)
	station.state.design.station_id = "other"
	art.present(original, ship.state, station.state)
	check("other_identity", art.peer.visible, true)
	art.present({"axial_m": 1600000.0}, ship.state, {})
	check("distant_frame", art.port_center.is_finite() and art.camera.fov >= 1.0, true)
	print("DONE ", count)
	quit(1 if failed else 0)

func capture(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("render." + tag, frame.save_png("res://reports/loom-" + tag + ".png"), OK)
	var bright := 0
	var warm := 0
	for x in range(312, 932, 3):
		for y in range(146, 652, 3):
			var color := frame.get_pixel(x, y)
			if color.r > 0.75 and color.g > 0.69 and color.b > 0.58:
				bright += 1
			if color.r > 0.58 and color.g < 0.77 * color.r and color.b < 0.56 * color.r:
				warm += 1
	check("visible." + tag, bright > 0 and warm > 0, true)

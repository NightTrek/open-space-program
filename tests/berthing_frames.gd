extends "res://tests/coupled_recovery.gd"
## Keep the close-up camera in the chaser's inertial frame. The receiver
## can enter another sphere before the chaser. Their rendered separation
## must continue to agree with the physical distance between the collars.
const Observer = preload("res://client/berthing/observer.gd")


func _initialize() -> void:
	call_deferred("_observe_passage")


func _observe_passage() -> void:
	var line := Line.new()
	var start := 24005.375
	var level := LEVEL.duplicate()
	level.gap_m = 40.0
	check("optics.epoch", line.advance_to(start), true)
	check("optics.rehearsal", line.rehearse({}, {}, 2, 2, level), true)
	check("optics.end", line.berth("end"), true)
	var place := System.convert([0.0, 0.0, System.sphere("skein") + 50.0],
		[0.0, 0.0, -500.0], "skein", "vela", start)
	_seed(line, place, "optics")
	check("optics.pair", line.pair_flights(1, 2), true)
	var eye := Observer.new()
	eye.size = Vector2(840, 620)
	root.add_child(eye)
	var pair := line.berthing()
	for sample in [["outside", 0.0, "vela", "vela"], ["straddling", 0.1125, "vela", "skein"],
			["inside", 0.25, "skein", "skein"]]:
		var tag: String = "optics." + sample[0]
		check(tag + ".advance", line.advance_to(start + sample[1]), true)
		check(tag + ".primary", System.primary(pair.primary.state.environment), sample[2])
		check(tag + ".target", System.primary(pair.target.state.environment), sample[3])
		if sample[0] == "straddling":
			# An independent pair started at this instant must be just as
			# valid as a pair already being tracked when the receiver arrived.
			check("optics.end_across", line.berth("end"), true)
			var points: Array = line.companions().map(func(body): return body.snapshot())
			check("optics.reconnect", line.pair_flights(1, 2), true)
			if not line.berthing():
				break
			check("optics.no_jump", line.companions().map(func(body): return body.snapshot()) == points, true)
			reopen(line, "optics.split")
			pair = line.berthing()
		var before := line.snapshot()
		var reading: Dictionary = pair.view()
		eye.sync(pair, reading)
		await process_frame
		check(tag + ".unchanged", line.snapshot() == before, true)
		check(tag + ".distance", eye.faces[1].origin.length(), reading.distance_m, 0.00002)
		for index in 2:
			var port: Dictionary = reading.a if index == 0 else reading.b
			var shell: MeshInstance3D = eye.hulls[index].parts[port.id]
			var offset: float = shell.global_position.distance_to(eye.faces[index].origin)
			check(tag + ".collar." + str(index), offset <= shell.get_aabb().size.y, true)
			check(tag + ".in_frame." + str(index), Rect2(Vector2.ZERO, eye.size).has_point(eye.project(index)), true)
	print("DONE ", count)
	quit(1 if failed else 0)

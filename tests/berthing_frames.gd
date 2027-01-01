extends "res://tests/coupled_recovery.gd"
## Keep the close-up camera in the chaser's inertial frame. The receiver
## can enter another sphere before the chaser. Their rendered separation
## must continue to agree with the physical distance between the collars.
const Observer = preload("res://client/berthing/observer.gd")
const Docking = preload("res://client/berthing/view.gd")


func _initialize() -> void:
	call_deferred("_observe_passage")


func _click(button: Button) -> void:
	var at := button.get_global_rect().get_center()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)


func _inspect_ports(panel: Docking, pair: Pair, tag: String) -> void:
	var selected := pair.view()
	# Independently put Beacon House's other collar in Plover's frame.
	# Only the receiver has reached Skein at the middle sample.
	var receiver: Dictionary = pair.target.state.duplicate()
	if receiver.environment != pair.primary.state.environment:
		var epoch: float = pair.primary.reference.launch_epoch_s + pair.primary.state.tick / float(pair.primary.state.hz)
		var moon := System.local("skein", epoch)
		receiver.position_m = F.add(receiver.position_m, moon.position_m)
		receiver.velocity_mps = F.add(receiver.velocity_mps, moon.velocity_mps)
	var other := Pair.Ports.face(receiver, Pair.Ports.choose(pair.target, 6))
	var picker := panel.collars
	_click(panel.ui.buttons.Ports)
	check(tag + ".open", picker._distance.is_visible_in_tree() and not picker.get_node("TargetNext").disabled
		and [selected.a.id, selected.b.id] == [2, 2], true)
	for id in [2, 6]:
		if id == 6:
			_click(picker.get_node("TargetNext"))
		var expected := selected if id == 2 else Pair.Ports.relative(selected.a, other)
		var text := " ".join(picker._distance.text.split(" ", false))
		check(tag + ".target" + str(id), [picker._titles[0].text.get_slice(" ", 0),
			picker._titles[1].text.get_slice(" ", 0), text], ["#2", "#%d" % id,
			"Range %.2f m / Closure %+.3f m/s / Axis error %.2f°" % [
				expected.distance_m, expected.closure_mps, expected.alignment_deg]])
	_click(picker.get_node("Close"))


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
	var panel := Docking.new()
	var requests := []
	panel.command_requested.connect(func(action, _args): requests.append(action))
	panel.play_requested.connect(func(on): requests.append(on))
	panel.advance.connect(func(seconds): requests.append(seconds))
	panel.back.connect(func(): requests.append("back"))
	root.add_child(panel)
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
		panel.present(pair)
		await process_frame
		check(tag + ".unchanged", line.snapshot() == before, true)
		check(tag + ".distance", eye.faces[1].origin.length(), reading.distance_m, 0.00002)
		for index in 2:
			var port: Dictionary = reading.a if index == 0 else reading.b
			var shell: MeshInstance3D = eye.hulls[index].parts[port.id]
			var offset: float = shell.global_position.distance_to(eye.faces[index].origin)
			check(tag + ".collar." + str(index), offset <= shell.get_aabb().size.y, true)
			check(tag + ".in_frame." + str(index), Rect2(Vector2.ZERO, eye.size).has_point(eye.project(index)), true)
		_inspect_ports(panel, pair, tag + ".ports")
		check(tag + ".ports.passive", not panel.collars.visible and requests.is_empty() and not panel.running
			and panel.pair == pair and panel.reading == reading and line.snapshot() == before, true)
	print("DONE ", count)
	quit(1 if failed else 0)

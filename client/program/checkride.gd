extends RefCounted
## Runs only on explicit -- --self-test. Exercise the exported PCK and GUI
## without using, replacing or restoring any existing program checkpoint.


static func run(app: Control) -> void:
	var tree := app.get_tree()
	var path := "user://checkride-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	app.slot = path
	app.panels.Training.slot = path + ".freight"
	var steps := [
		["Nav/Yard", "Yard"], ["Yard/Launch", "Flight"], ["Flight/Jump", "Flight"],
		["Nav/Map", "Map"], ["Nav/Save", "Map"], ["Nav/Restore", "Home"],
		["Nav/Flight", "Flight"], ["Flight/Return", "Flight"], ["Flight/Jump", "Flight"],
		["Nav/Log", "Log"], ["Nav/Training", "Training"], ["Training/Pilot", "Training"],
		["Training/Entry", "Training"], ["Training/Trim", "Training"],
		["Training/Glide", "Training"], ["Training/Brake", "Training"],
		["Training/Settle", "Training"], ["Training/Tick", "Training"],
		["Training/Advance", "Training"]]
	var failure := ""
	var saved_at := 0.0
	await tree.process_frame
	for i in steps.size():
		var id: String = steps[i][0]
		var button := app.get_node_or_null(id) as Button
		if not button or not button.is_visible_in_tree() or button.disabled:
			failure = "Unavailable control " + id
			break
		for down in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = button.get_global_rect().get_center()
			click.pressed = down
			tree.root.push_input(click, true)
			await tree.process_frame
		if app.page != steps[i][1]:
			failure = "Page after " + id
			break
		if i == 4:
			if not FileAccess.file_exists(path):
				failure = "Program file missing"
				break
			saved_at = app.world.clock_s
			app.world = preload("res://core/program/fleet.gd").new()
		if i == 5 and not is_equal_approx(app.world.clock_s, saved_at):
			failure = "Program clock not restored"
			break
		if i in [2, 5, 8]:
			var expected := "landed" if i == 8 else "orbit"
			if not app.world.active() or app.world.active().state.phase != expected:
				failure = "Vehicle state after " + id
				break
	if failure.is_empty() and app.panels.Training.mission.next_action() != "complete":
		failure = "Training settlement"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	if failure:
		push_error(failure)
		tree.quit(1)
	else:
		print("SELF-TEST PASS | orbit, disk restore, splashdown, docking, delivery")
		tree.quit(0)

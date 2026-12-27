extends RefCounted
## Native package smoke test. Use real clicks and a private, disposable slot.


static func run(app: Control) -> void:
	var tree := app.get_tree()
	var path := "user://sandbox-self-test-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	app.slot = path
	await tree.process_frame
	var failure := await _journey(app, tree)
	for suffix in ["", ".bak", ".tmp", ".bak.tmp"]:
		var file: String = path + ".workshop" + suffix
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
	if failure:
		printerr("SELF-TEST FAIL | " + failure)
		tree.quit(1)
	else:
		print("SELF-TEST PASS | flight centre, sandbox bays, assembly library, launch site, load paths, launch heading, powered ascent, robot pilot, attitude, map, orbital atlas, pass analysis, gravity study, flyby search, route comparison, burn planner, descent, docking, approach planner, flight selection, save and backup, runway instruments")
		tree.quit()


static func _journey(app, tree: SceneTree) -> String:
	var initial: Dictionary = app.session.library.bench.snapshot()
	var saved := {}
	var sight := {}
	var before_map := {}
	var rollout := {}
	var inspecting := false
	var before_pair := {}
	var steps := [
		["AssemblyFloor/Toolbar/Engineering", "Workshop"],
		["Nav/Centre", "Centre"], ["Centre/Vertical", "Workshop"],
		["Workshop/Horizontal", "Workshop"], ["Workshop/Vertical", "Workshop"],
		["Workshop/Files", "Workshop"], ["Workshop/Overlay/Assemblies", "Workshop"],
		["Workshop/Assemblies/Back", "Workshop"],
		["Workshop/Site", "Workshop"], ["Workshop/Overlay/Site0", "Workshop"],
		["Workshop/Analysis", "Workshop"], ["Workshop/Overlay/Loads", "Workshop"],
		["Workshop/LoadPaths/Next", "Workshop"], ["Workshop/LoadPaths/Back", "Workshop"],
		["Nav/Save", "Workshop"], ["Workshop/Fly", "Range"],
		["FlightView/Top/Map", "Range"], ["FlightView/Top/Map", "Range"],
		["FlightView/Top/Details", "Range"], ["Nav/Flight", "Range"], ["FlightView/Top/Details", "Range"],
		["Range/Measure", "Range"], ["Range/Report/Focus6", "Range"], ["Range/Report/Structure", "Range"],
		["Range/LoadPaths/Watch", "Range"], ["Range/LoadPaths/Back", "Range"],
		["Range/Power/Departure", "Range"], ["Range/Departure/West", "Range"], ["Range/Departure/Back", "Range"],
		["Range/Power/Full", "Range"], ["Range/Power/Stage", "Range"],
		["Range/Time/Jump", "Range"],
		["Nav/Centre", "Centre"], ["Centre/Fleet/Rows/Piece0", "Centre"], ["Centre/Resume", "Range"],
		["Range/Time/Pilot", "Range"], ["Range/Oriel/Mark", "Range"], ["Range/Oriel/Watch", "Range"],
		["Range/Measure", "Range"], ["Range/Report/Focus6", "Range"], ["Range/Report/Structure", "Range"],
		["Range/LoadPaths/Applied", "Range"], ["Range/LoadPaths/Sources/aero", "Range"],
		["Range/LoadPaths/Back", "Range"], ["Range/Attitude/Steering", "Range"],
		["Range/Pointing/Prograde", "Range"], ["Range/Pointing/Return", "Range"],
		["Range/Map", "Range"],
		["Range/Chart/System", "Range"], ["Range/Atlas/Console/System", "Range"],
		["Range/Atlas/Console/Gravity", "Range"], ["Range/Atlas/Gravity/Aim", "Range"],
		["Range/Atlas/Gravity/Aiming/Back", "Range"], ["Range/Atlas/Gravity/Back", "Range"],
		["Range/Atlas/Console/Target", "Range"], ["Range/Atlas/Console/Passes", "Range"],
		["Range/Atlas/Passes/Back", "Range"], ["Range/Atlas/Console/Transfer", "Range"], ["Range/Atlas/Console/Compare", "Range"],
		["Range/Atlas/Routes/Back", "Range"], ["Range/Atlas/Console/Back", "Range"],
		["Range/Landing", "Range"], ["Range/Descent/Here", "Range"], ["Range/Descent/Back", "Range"],
		["Range/Burns", "Range"], ["Planner/Return", "Range"],
		["Nav/Save", "Range"], ["Nav/Workshop", "Workshop"],
		["Nav/Backup", "Workshop"], ["Nav/Restore", "Range"],
		["Range/Flights", "Range"], ["Range/Report/Focus0", "Range"],
		["Range/Flights", "Range"], ["Range/Report/Rehearse", "Range"],
		["Range/Docking/Pairing/Cancel", "Range"],
		["Range/Flights", "Range"], ["Range/Report/Rehearse", "Range"],
		["Range/Docking/Pairing/Confirm", "Range"], ["Range/Docking/Flight/Console/Guide", "Range"],
		["Range/Docking/Flight/Console/Advance", "Range"], ["Range/Docking/Flight/Console/Return", "Range"],
		["Nav/Save", "Range"], ["Nav/Restore", "Range"], ["Range/Flights", "Range"],
		["Range/Report/Resume", "Range"], ["Range/Docking/Flight/Console/Return", "Range"],
		["Range/Flights", "Range"], ["Range/Report/End", "Range"],
		["Range/Flights", "Range"], ["Range/Report/Live", "Range"],
		["Range/Docking/Pairing/Plan", "Range"], ["Range/Docking/Approach/Back", "Range"],
		["Range/Docking/Pairing/Cancel", "Range"],
		["Nav/Workshop", "Workshop"], ["Workshop/Horizontal", "Workshop"], ["Workshop/Site", "Workshop"],
		["Workshop/Overlay/EditPad", "Workshop"], ["Workshop/Overlay/Pad/Apply", "Workshop"],
		["Workshop/Fly", "Range"],
		["Range/Power/Runway", "Range"], ["Range/Aircraft/Pattern", "Range"], ["Range/Aircraft/Return", "Range"]]
	for index in steps.size():
		var id: String = steps[index][0]
		var button := app.get_node_or_null(id) as Button
		if id == "Planner/Return":
			button = app.get_node("Range/Planner").find_child("Return", true, false) as Button
		if not button or not button.is_visible_in_tree() or button.disabled:
			return "Unavailable control " + id
		for down in [true, false]:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.position = button.get_global_rect().get_center()
			event.pressed = down
			tree.root.push_input(event, true)
			await tree.process_frame
		if app.page != steps[index][1]:
			return "Wrong page after " + id
		if id.begins_with("FlightView/") or id == "Nav/Flight":
			if app.panels.Range.rate != 0.0 or app.session.snapshot() != rollout:
				return "Flight changed while switching instruments"
		match id:
			"AssemblyFloor/Toolbar/Engineering":
				if not app.panels.Workshop.inspector.is_visible_in_tree() or not app.nav.visible:
					return "Engineering desk did not open"
				if app.session.library.bench.snapshot() != initial:
					return "The layout switch changed the vehicle"
			"Nav/Centre":
				var menu = app.panels.Centre
				if menu.get_node("Vertical").model.rig.actors.size() != initial.parts.size():
					return "Assembly preview unavailable"
				if menu.get_node("Horizontal").model.rig.actors.size() != app.session.library.preview_bay("horizontal").parts.size():
					return "Aircraft preview unavailable"
				if menu.get_node("Resume").disabled == (app.session.line.active() != null):
					return "Flight centre availability disagrees with the live fleet"
				sight = app.session.line.snapshot().duplicate(true)
			"Centre/Resume":
				if app.session.line.snapshot() != sight or app.panels.Range.rate != 0.0:
					return "Resuming a flight changed its state"
			"Workshop/Horizontal":
				if app.session.library.bench.bay != "horizontal" or app.session.library.bench.title != "Swift":
					return "Aircraft design missing"
			"Workshop/Vertical":
				if app.session.library.bench.snapshot() != initial:
					return "Launcher changed between bays"
			"Workshop/Overlay/Assemblies":
				var shelf := app.get_node_or_null("Workshop/Assemblies") as Control
				if not shelf or not shelf.is_visible_in_tree() or shelf.get_node("Size").text != "2":
					return "Could not inspect the selected tank and motor"
			"Workshop/Assemblies/Back":
				if app.get_node("Workshop/Assemblies").visible or app.session.library.bench.snapshot() != initial:
					return "Opening the assembly library changed the design"
			"Workshop/Overlay/EditPad":
				var bearing := app.get_node("Workshop/Overlay/Pad/Bearing") as LineEdit
				if not bearing or not bearing.is_visible_in_tree():
					return "Could not choose a runway heading"
				bearing.grab_focus()
				bearing.select_all()
				for digit in "37":
					for down in [true, false]:
						var key := InputEventKey.new()
						key.pressed = down
						key.keycode = digit.unicode_at(0)
						key.unicode = key.keycode
						tree.root.push_input(key, true)
				await tree.process_frame
			"Workshop/Overlay/Pad/Apply":
				if absf(rad_to_deg(app.session.launch_site().pad.azimuth_rad) - 37.0) > 1e-8:
					return "The runway bearing did not reach the rollout"
			"Workshop/Overlay/Site0":
				if app.get_node("Workshop/Overlay").visible or app.session.launch_site().key.body_id != "vela":
					return "The launch sites failed to return to the Vela bay"
				if app.session.library.bench.snapshot() != initial or app.session.line.active():
					return "Selecting the launch site changed or flew the design"
			"Workshop/LoadPaths/Next":
				var design = app.get_node("Workshop/LoadPaths").model
				if design.id != 7 or design.chain != [7, 6, 5, 4, 3, 1]:
					return "Could not trace the engine to the capsule"
			"Range/Time/Pilot":
				var crew = app.get_node("Range/Oriel")
				if not crew.is_visible_in_tree() or not crew.reading.ok or not crew.reading.launch:
					return "Survey pilot missing the launch point"
				sight = app.session.line.snapshot().duplicate(true)
			"Range/Oriel/Mark":
				var fix: Dictionary = app.get_node("Range/Oriel").reading
				if fix.source != "mark" or fix.distance_m != 0.0 or fix.bearing_rad != null:
					return "Survey mark is not directly below the vehicle"
			"Range/Oriel/Watch":
				if not app.get_node("Range/Time/Hint").text.begins_with("Mark ") or app.session.line.snapshot() != sight:
					return "Survey watch failed or changed the flight"
			"Range/LoadPaths/Sources/aero":
				var desk = app.get_node("Range/LoadPaths")
				if not desk.model.report.live or desk.model.id != 7 or desk.get_node("Sources").item().force_n[1] >= 0.0:
					return "Missing aerodynamic load on the climbing stack"
			"Workshop/Fly":
				if not app.panels.Range.sky.visible or app.panels.Range.chart.visible:
					return "Rollout opened the previous vehicle's map"
				rollout = app.session.snapshot().duplicate(true)
			"FlightView/Top/Map":
				inspecting = not inspecting
				var wide := app.get_node("Range/Chart/OrbitalView") as Control
				if wide.is_visible_in_tree() != inspecting or app.panels.Range.sky.visible == inspecting:
					return "Map switch did not change the flight view"
			"FlightView/Top/Details", "Nav/Flight":
				var compact := id == "Nav/Flight"
				if app.get_node("FlightView/Exterior/Dial").is_visible_in_tree() != compact:
					return "Wrong attitude instrument after " + id
				if app.get_node("Range/Power").is_visible_in_tree() == compact:
					return "Wrong flight controls after " + id
			"Range/Aircraft/Pattern":
				var runway = app.get_node("Range/Aircraft")
				if not runway.is_visible_in_tree() or runway.reading.is_empty() or app.session.line.aircraft().active():
					return "The runway preview changed the new flight"
				if absf(runway.reading.runway_deg - 37.0) > 1e-8:
					return "Aircraft instruments disagree with the chosen strip"
			"Range/Aircraft/Return":
				if not app.panels.Range.sky.visible or app.get_node("Range/Aircraft").visible:
					return "Runway instruments failed to return control"
			"Range/Departure/West":
				var climb = app.get_node("Range/Departure")
				if not climb.is_visible_in_tree() or climb.reading.plan.heading_deg != 270.0 or app.session.line.computer().active():
					return "Could not preview a westbound launch"
			"Range/Time/Jump":
				while app.panels.Range.busy():
					await tree.physics_frame
				var model = app.session.line.active()
				if not model or model.state.thrust_n <= 0.0 or model.state.vertical_mps <= 0.0:
					return "Powered ascent failed"
			"Range/Map":
				if not app.panels.Range.chart.visible:
					return "Map missing"
				before_map = app.session.line.snapshot()
			"Range/Chart/System":
				var atlas := app.get_node_or_null("Range/Atlas") as Control
				if not atlas or not atlas.is_visible_in_tree() or atlas.ship != app.session.line.active():
					return "Orbital atlas missing or showing a different flight"
			"Range/Atlas/Console/System":
				if app.get_node("Range/Atlas").frame_mode != "system":
					return "Atlas did not switch to the full system"
			"Range/Atlas/Console/Gravity":
				if not app.get_node("Range/Atlas/Gravity").is_visible_in_tree():
					return "The gravity study did not open"
				while app.get_node("Range/Atlas").working():
					await tree.process_frame
			"Range/Atlas/Gravity/Aim":
				if not app.get_node("Range/Atlas/Gravity/Aiming").is_visible_in_tree():
					return "Could not open the flyby search"
			"Range/Atlas/Gravity/Aiming/Back":
				if app.get_node("Range/Atlas/Gravity/Aiming").visible or app.session.line.snapshot() != before_map:
					return "Leaving the flyby search changed the flight"
			"Range/Atlas/Gravity/Back":
				if app.get_node("Range/Atlas/Gravity").visible or app.session.line.snapshot() != before_map:
					return "The gravity study changed the flight"
			"Range/Atlas/Passes/Back":
				if app.get_node("Range/Atlas/Passes").visible or app.session.line.snapshot() != before_map:
					return "A pass scan changed the flight"
			"Range/Atlas/Routes/Back":
				if app.get_node("Range/Atlas/Routes").visible or app.session.line.snapshot() != before_map:
					return "A transfer comparison changed the flight"
			"Range/Atlas/Console/Back":
				if not app.panels.Range.chart.visible or app.get_node("Range/Atlas").visible:
					return "Atlas did not return to the local map"
				if app.session.line.snapshot() != before_map:
					return "Inspecting the orbital atlas changed the flight"
			"Range/Descent/Here":
				var report: Dictionary = app.get_node("Range/Descent").reading
				if not report.ok or report.primary != "vela" or not report.site or report.target.distance_m > 0.001:
					return "Could not mark the ground beneath the rocket"
			"Range/Descent/Back":
				if not app.panels.Range.chart.visible or app.session.line.snapshot() != before_map:
					return "Surveying a site changed the camera or the flight"
			"Range/Burns":
				var desk := app.get_node_or_null("Range/Planner") as Control
				if not desk or not desk.is_visible_in_tree() or app.panels.Range.chart.visible:
					return "Burn planner missing"
				if desk.ship != app.session.line.active() or desk.queue != app.session.line.burns():
					return "Burn planner opened on another vehicle"
			"Planner/Return":
				if not app.panels.Range.chart.visible or app.get_node("Range/Planner").visible:
					return "Planner did not return to the flight map"
			"Nav/Save":
				if not FileAccess.file_exists(app.slot + ".workshop") or FileAccess.file_exists(app.slot):
					return "Wrong checkpoint path"
				saved = app.session.snapshot()
			"Nav/Backup":
				if app.session.line.active() or app.session.library.bench.snapshot() != initial:
					return "Earlier checkpoint missing"
			"Nav/Restore":
				if app.session.snapshot() != saved or app.panels.Range.rate != 0.0:
					return "Flight did not resume paused"
			"Range/Docking/Pairing/Plan":
				var approach := app.get_node_or_null("Range/Docking/Approach") as Control
				if not approach or not approach.is_visible_in_tree() or not approach.plan.now():
					return "Approach preview is missing"
				if approach.plan.now().primary != app.session.line.active() or app.session.line.berthing() != null:
					return "Approach preview changed the pilots"
			"Range/Report/Rehearse", "Range/Report/Live":
				before_pair = app.session.line.snapshot()
			"Range/Docking/Pairing/Cancel":
				if app.session.line.snapshot() != before_pair or app.get_node("Range/Docking").visible:
					return "Cancelling a docking preview changed the range"
			"Range/Docking/Pairing/Confirm":
				var ids: Array = app.session.line.berth_ids()
				if ids.size() != 2 or ids[0] == ids[1] or app.session.line.flights.size() != before_pair.flights.size() + 2:
					return "Practice did not add two independent flights"
			"Range/Docking/Flight/Console/Advance":
				while app.panels.Range.busy():
					await tree.physics_frame
				var state: Dictionary = app.session.line.berthing().view()
				if state.mode != "guide" or state.used_kg <= 0.0 or state.gap_m >= 40.0:
					return "Guided approach failed"
			"Range/Report/Resume":
				if not app.get_node("Range/Docking/Flight").is_visible_in_tree() or app.session.line.berthing().view().mode != "guide":
					return "Saved approach did not resume"
			"Range/Report/Focus0":
				if app.panels.Range.get_node("Report").visible:
					return "Flight selection failed"
	return ""

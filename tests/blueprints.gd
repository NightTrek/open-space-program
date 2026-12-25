extends "res://tests/drafting.gd"
const Library = preload("res://core/drafting/library.gd")


func _initialize() -> void:
	var store := Library.new()
	var p = store.bench
	var v := Review.inspect(p.resolved())
	check("first", v.stages.size(), 2)
	# Pod, canopy, upper tank, upper motor, collar, lower tank and lower motor.
	var upper := 700.0 + 48.0 + 520.0 + 5700.0 + 280.0
	var loaded := upper + 30.0 + 1800.0 + 20000.0 + 1200.0
	check("staged_mass", v.mass_kg, loaded)
	check("first_motor", v.thrust_n, 480000.0 * 0.908, 0.01)
	check("first_feed", v.stages[0].burn_s, 20000.0 / 150.0, 0.00001)
	check("second_feed", v.stages[1].burn_s, 5700.0 / 30.0, 0.00001)
	check("second_mass", v.stages[1].mass_kg, 7248.0, 0.00001)
	check("second_drop", v.stages[1].detached, 3)
	check("engine_count", v.engines, 1)
	check("warnings", v.problems, [])
	var vacuum := Review.inspect(p.resolved(), 0.0, 0.0)
	var ideal := 3200.0 * log(loaded / (loaded - 20000.0)) + 3500.0 * log(upper / (upper - 5700.0))
	check("vacuum_dv", vacuum.dv_mps, ideal, 0.0001)
	check("atmosphere_cost", v.dv_mps < vacuum.dv_mps, true)
	check("file", store.file(), 1)
	check("clean", store.dirty(), false)
	check("rename", p.rename_design("Spire II"), true)
	check("dirty", store.dirty(), true)
	check("copy", store.file(true), 2)
	check("save_as", store.files[1].name, "Spire")
	check("name", store.files[2].name, "Spire II")
	check("air", store.example("swift"), true)
	var plane := store.bench.resolved()
	check("horizontal_bay", plane.bay, "horizontal")
	check("jet", Review.inspect(plane).engines, 1)
	check("ground_support", Review.inspect(plane).gear, 3)
	check("wings", Review.inspect(plane).wing_m2 > 30.0, true)
	check("symmetry", Review.inspect(plane).com_m.x, 0.0, 0.0001)
	check("jet_no_vacuum", Review.inspect(plane, 0.0, 0.0).thrust_n, 0.0)
	check("file_plane", store.file(), 3)
	check("pin", store.toggle_pin("towline"), true)
	check("pin_missing", store.toggle_pin("absent"), false)
	check("short", store.example("dart"), true)
	check("dart_geometry", store.bench.resolved().parts.size(), 4)
	check("one_event", Review.inspect(store.bench.resolved()).stages.size(), 1)
	var feed := store.bench.selected
	var connected := Review.inspect(store.bench.resolved())
	check("isolate", store.bench.edit(feed, {"enabled": false}), true)
	var isolated := Review.inspect(store.bench.resolved())
	check("closed_valve_mass", isolated.mass_kg, connected.mass_kg)
	check("closed_valve_no_feed", isolated.thrust_n, 0.0)
	check("closed_valve_no_burn", isolated.burn_s, 0.0)
	check("reopen", store.bench.edit(feed, {"enabled": true}), true)
	check("restored_supply", Review.inspect(store.bench.resolved()).thrust_n, connected.thrust_n)
	check("recall", store.recall(1), true)
	check("name_back", store.bench.title, "Spire")
	var raw := store.snapshot()
	var clone := Library.new()
	check("restore", clone.restore(JSON.parse_string(JSON.stringify(raw, "", true, true))), true)
	check("pin_preserved", clone.favourites, ["towline"])
	check("vessel_count", clone.files.size(), 3)
	check("recall_plane", clone.recall(3), true)
	check("reopened", clone.bench.resolved() == plane, true)
	for damage in ["pin", "serial", "name", "duplicate", "orphan"]:
		var broken := store.snapshot()
		match damage:
			"pin": broken.pins.append("obscured")
			"serial": broken.serial = 1
			"name": broken.files[1].blueprint.name = 3
			"duplicate": broken.files.append(broken.files[1])
			"orphan": broken.files[2].blueprint.parts[2].parent = 0
		check("corrupt." + damage, store.restore(broken), false)
		check("survives." + damage, store.snapshot() == raw, true)
	check("blank", store.blank("horizontal"), true)
	check("old_available", store.recall(3), true)
	check("no_magic", store.recall(0), false)
	catalog_paths()
	print("DONE ", count)
	quit(1 if failed else 0)


func catalog_paths() -> void:
	# The inventory is exercised through the real attachment and persistence
	# path. A catalog of display-only rows cannot pass this sweep.
	var bad := []
	var connected := 0
	var usable := 0
	for part in Catalog.all().values():
		var p := Plan.new()
		if not p.place("pod") or not p.place(part.id, p.selected, "bottom"):
			bad.append(part.id + "/attach")
			continue
		var point := p.selected
		var saved := p.snapshot()
		var clone := Plan.new()
		if not clone.restore(saved) or clone.snapshot() != saved or clone.item(point).part_id != part.id:
			bad.append(part.id + "/restore")
			continue
		connected += 1
		var stats := Review.inspect(clone.resolved())
		if not is_equal_approx(stats.mass_kg, 700.0 + part.wet_kg):
			bad.append(part.id + "/mass")
			continue
		usable += 1
	check("all_parts_resolve", bad, [])
	check("all_parts_installed", connected, Catalog.all().size())
	check("all_parts_weighed", usable, Catalog.all().size())

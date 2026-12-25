extends "res://tests/program.gd"
## Real catalog, controls, 3D viewport, library and immutable roll-out.
const Builder = preload("res://client/drafting/builder.gd")
const Library = preload("res://core/drafting/library.gd")
const Line = preload("res://core/flightline/runway.gd")
var store := Library.new()
var line := Line.new()


func text_in(path: String, value: String) -> void:
	var field: LineEdit = app.get_node(path)
	field.grab_focus()
	field.select_all()
	for ch in value:
		for down in [true, false]:
			var event := InputEventKey.new()
			event.keycode = ch.to_upper().unicode_at(0)
			event.unicode = ch.unicode_at(0)
			event.pressed = down
			root.push_input(event, true)
	await process_frame


func inspect(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("render." + tag, frame.save_png("res://reports/" + tag + ".png"), OK)
	for band in 3:
		var light := 0
		var dark := 0
		for x in range([20, 350, 945][band], [318, 920, 1255][band], 3):
			for y in range(160, 770, 3):
				var v := frame.get_pixel(x, y).get_luminance()
				light += int(v > 0.51)
				dark += int(v < 0.24)
		check(tag + ".legible." + str(band), light > 90 and dark > 100, true)


func run() -> void:
	app = Builder.new()
	app.rollout.connect(func(blueprint): line.launch(blueprint))
	root.add_child(app)
	await process_frame
	app.present(store)
	await process_frame
	check("shelf_count", app.shelf.results.size(), Library.Plan.Catalog.all().size())
	check("whole", store.bench.resolved().parts.size(), 7)
	await inspect("tower")
	await click("Browse/Next")
	check("page", app.shelf.start, 6)
	await text_in("Browse/Search", "sprit")
	await click("Browse/Part0")
	check("sprit", app.shelf.picked, "sprit")
	await click("Browse/Pin")
	check("pin", store.favourites, ["sprit"])
	await click("Browse/Pinned")
	check("one_pin", app.shelf.results.size(), 1)
	await click("Browse/Details")
	check("specification", app.get_node("Overlay").visible, true)
	await inspect("part_card")
	await click("Overlay/Close")
	await click("Inspector/Side")
	await click("Inspector/Mirror")
	check("preview", app.ghosts.size(), 2)
	check("no_live_mass", store.bench.resolved().parts.size(), 7)
	await inspect("attach_pair")
	await click("Inspector/Commit")
	check("both_installed", store.bench.resolved().parts.size(), 9)
	check("select_pair", store.bench.linked(store.bench.selected).size(), 2)
	await click("Inspector/Adjust")
	await text_in("Inspector/Fill", "50")
	await click("Inspector/Apply")
	check("fuel", store.bench.item(store.bench.selected).fill, 0.5)
	await click("Inspector/Unlink")
	check("unlinked", store.bench.linked(store.bench.selected).size(), 1)
	await click("Undo")
	check("undo", store.bench.linked(store.bench.selected).size(), 2)
	await click("Redo")
	check("redo", store.bench.linked(store.bench.selected).size(), 1)
	await click("Inspector/Stages")
	await click("Inspector/Later")
	check("delay", store.bench.item(store.bench.selected).stage, 1)
	await inspect("sequencing")
	await click("SaveDesign")
	check("archive", store.files.size(), 1)
	await click("Analysis")
	check("metrics", app.stats.fuel_kg, 27200.0)
	await inspect("performance")
	await click("Overlay/Close")
	await click("Files")
	await click("Overlay/Swift")
	check("airframe", store.bench.bay, "horizontal")
	await inspect("hangar")
	await click("Fly")
	check("commission", line.flights.size(), 1)
	check("flown_design", line.blueprint() == store.bench.snapshot(), true)
	await click("Vertical")
	check("orientation", store.bench.bay, "vertical")
	check("unmodified", line.active().state.bay, "horizontal")
	await click("Files")
	await click("Overlay/Open0")
	check("old_plan", store.bench.resolved().parts.size(), 9)
	check("saved_stage", store.bench.item(store.bench.selected).stage, 1)
	await click("Files")
	await click("Overlay/BlankPlane")
	check("empty_hall", store.bench.selected, 0)
	await click("Browse/Pinned")
	await text_in("Browse/Search", "swift_cockpit")
	await click("Browse/Part0")
	await click("Inspector/Commit")
	check("first_cockpit", store.bench.item(store.bench.selected).part_id, "swift_cockpit")
	print("DONE ", count)
	quit(1 if failed else 0)

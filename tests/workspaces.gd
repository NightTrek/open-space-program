extends "res://tests/program.gd"
## A second component can propose its own routes without ever receiving
## authority over another section's existing panels or saved timeline.
const Registry = preload("res://client/workspaces/registry.gd")


class Example:
	extends "res://client/workspaces/section.gd"
	var names: Array

	func _init(ids: Array) -> void:
		names = ids

	func routes() -> Array:
		return names


func _registrations() -> void:
	var registry := Registry.new()
	var known := Example.new(["Observatory", "Drift"])
	check("pages.accept", registry.register(known), true)
	check("pages.first", registry.lookup("Observatory") == known, true)
	check("pages.second", registry.lookup("Drift") == known, true)
	check("pages.fleet_by_default", known.separate_checkpoint(), false)
	check("pages.unknown", registry.lookup("Missing") == null, true)
	var cases := {"duplicate": ["Echo", "Echo"], "shadow": ["Transfer", "Drift"],
		"empty": [], "blank": [""], "wrong_type": [2], "path": ["One/Two"],
		"reserved": ["Third", "Flight"]}
	for label in cases:
		var proposal := Example.new(cases[label])
		check("pages." + label, registry.register(proposal, ["Flight"]), false)
		check("pages." + label + ".explain", not registry.reason.is_empty(), true)
	check("pages.original_owner", registry.lookup("Drift") == known, true)
	check("pages.no_partial", registry.lookup("Echo") == null and registry.lookup("Transfer") == null
		and registry.lookup("Third") == null, true)
	check("pages.reuse", registry.register(Example.new(["Transfer"])), true)
	check("pages.clear", registry.reason, "")


func run() -> void:
	_registrations()
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://workspace-port.json"
	root.add_child(app)
	await process_frame
	var section = app.spaces.lookup("Workshop")
	check("pages.packaged", section != null, true)
	if not section:
		quit(1)
		return
	check("pages.single_section", app.spaces.lookup("Vertical") == section and
		app.spaces.lookup("Horizontal") == section and app.spaces.lookup("Range") == section, true)
	check("pages.lazy", section.views.is_empty() and not section.session, true)
	check("pages.custom_save", section.separate_checkpoint(), true)
	check("pages.no_legacy_match", app.spaces.lookup("Campaign") == null, true)
	var original: Dictionary = app.world.snapshot()
	await click("Home/Range")
	check("pages.empty_range", app.page, "Workshop")
	var library = section.session.library
	check("pages.tower", library.bench.bay, "vertical")
	var bench = app.panels.Workshop
	await click("Nav/Restore")
	check("pages.empty_restore", app.page == "Workshop" and section.session.library == library, true)
	await click("Nav/Save")
	check("pages.file", FileAccess.file_exists(app.slot + ".workshop"), true)
	check("pages.independent_file", FileAccess.file_exists(app.slot), false)
	await click("Nav/Home")
	await click("Home/Horizontal")
	check("pages.same_panel", app.panels.Workshop == bench and section.views.size() == 1, true)
	check("pages.hangar", section.session.library.bench.bay, "horizontal")
	await click("Nav/Restore")
	check("pages.restored_bay", section.session.library.bench.bay, "vertical")
	await click("Nav/Home")
	check("pages.campaign_untouched", original == app.world.snapshot(), true)
	print("DONE ", count)
	quit(1 if failed else 0)

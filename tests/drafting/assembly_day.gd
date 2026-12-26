extends "res://tests/sandbox_day.gd"
## Build a different rocket with the two saved parts through player input.
## Keep the hardware installed when its source entry is removed, then fly.
const Wire = preload("res://core/storage/wire.gd")
const RECEIPT := "user://assembly-day.receipt"
const SHELF := "Workshop/Assemblies/"
const INSPECT := "Workshop/Inspector/"
const NAME := "Beryl lower stage"
var shelf
var bay


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id":"ASSEMBLY." + id, "ok":ok, "actual":actual, "expected":expected}))


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://assembly-day.json"
	root.add_child(app)
	await process_frame
	bay = app.panels.Workshop
	var phase := OS.get_cmdline_user_args()
	if phase.has("assembly_recall"):
		await _reuse()
	elif phase.has("assembly_install"):
		await _install()
	elif phase.has("assembly_release"):
		await _release()
	elif phase.has("assembly_resume"):
		await _resume()
	else:
		await _record()
	print("DONE ", count)
	quit(1 if failed else 0)


func _save_state(tag: String) -> void:
	await click("Nav/Save")
	check(tag + ".file", FileAccess.file_exists(app.slot + ".workshop"), true)
	var file := FileAccess.open(RECEIPT, FileAccess.WRITE)
	file.store_string(JSON.stringify(Wire.encode(app.session.snapshot())))
	file.close()


func _restore(tag: String, page := "Workshop") -> bool:
	await click("Nav/Restore")
	check(tag + ".page", app.page, page)
	var recorded: Variant = Wire.decode(JSON.parse_string(FileAccess.get_file_as_string(RECEIPT)))
	check(tag + ".same", app.session.snapshot() == recorded, true)
	check(tag + ".private", not FileAccess.file_exists(app.slot), true)
	store = app.session.library
	line = app.session.line
	return not failed


func _browse(tag: String) -> bool:
	await click("Workshop/Files")
	var access = app.get_node_or_null("Workshop/Overlay/Assemblies")
	check(tag + ".access", access != null and access.is_visible_in_tree(), true)
	if not access:
		return false
	check(tag + ".room", not access.get_rect().intersects(app.get_node("Workshop/Overlay/Close").get_rect()), true)
	await click("Workshop/Overlay/Assemblies")
	shelf = bay.get_node_or_null("Assemblies")
	check(tag + ".open", shelf != null and shelf.is_visible_in_tree() and not bay.popup.visible, true)
	if not shelf:
		return false
	check(tag + ".full", shelf.get_global_rect() == Rect2(0, 76, 1280, 720), true)
	return not failed


func _record() -> void:
	store = app.session.library
	var before := store.bench.snapshot()
	check("capture.cask", store.bench.item(store.bench.selected).part_id, "cask")
	# A fresh sandbox once let Tab reach Roll out behind this dialog.
	await click("Workshop/Files")
	for i in 4:
		await press(KEY_TAB)
	var owner_control := root.gui_get_focus_owner()
	check("capture.foreground", owner_control != null and bay.popup.is_ancestor_of(owner_control), true)
	if owner_control == bay.get_node("Fly"):
		await press(KEY_ENTER)
	check("capture.no_launch", app.page == "Workshop" and app.session.line.flights.is_empty(), true)
	await press(KEY_ESCAPE)
	check("capture.return", root.gui_get_focus_owner() == bay.get_node("Files"), true)
	if not await _browse("capture"):
		return
	check("capture.size", shelf.get_node("Size").text, "2")
	check("capture.empty", store.assembly_index().size(), 0)
	await text_in(SHELF + "Name", NAME)
	await click(SHELF + "Capture")
	var index := store.assembly_index()
	check("capture.first", index.size(), 1)
	if index.is_empty():
		return
	var record := store.assembly(index[0].id)
	check("capture.title", record.name, NAME)
	check("capture.hardware", record.parts.map(func(part): return part.part_id), ["cask","towline"])
	check("capture.stage", record.parts.back().stage, 0)
	check("capture.root", record.part_id, "cask")
	check("capture.selection", shelf.selected_id, index[0].id)
	check("capture.untouched", before == store.bench.snapshot(), true)
	await click(SHELF + "Ports")
	await click(SHELF + "Explode")
	await inspect("assembly_archive")
	await _save_state("capture")
	check("capture.remains", shelf.is_visible_in_tree(), true)
	await click(SHELF + "Back")
	check("capture.closed", not shelf.visible, true)
	check("capture.focus", bay.get_node("Files").has_focus(), true)


func _reuse() -> void:
	if not await _restore("reuse"):
		return
	check("reuse.one", store.assembly_index().size(), 1)
	await click("Nav/New")
	check("reuse.blank", store.bench.selected, 0)
	await text_in("Workshop/Title", "Aster")
	for id in ["pod", "veil_400", "drum", "kite", "split_160"]:
		if id == "drum":
			await click(INSPECT + "Prev")
			check("reuse.pod", store.bench.selected, 1)
		if not await _attach(id, 1 if id in ["kite", "split_160"] else 0):
			return
	var five := store.bench.snapshot()
	if not await _browse("reuse"):
		return
	await text_in(SHELF + "Search", "beryl")
	check("reuse.selection", shelf.selected_id == store.assembly_index()[0].id, true)
	await click(SHELF + "Collection/Row0")
	await _shortcut(KEY_Z)
	check("reuse.no_history", store.bench.snapshot() == five, true)
	await click(SHELF + "Place")
	check("reuse.preview", not shelf.visible and bay.inspector.assembly_id > 0, true)
	check("reuse.ghosts", bay.ghosts.size(), 2)
	check("reuse.dormant", store.bench.snapshot() == five, true)
	await click(INSPECT + "Below")
	await click(INSPECT + "AssemblyStages")
	var menu: PopupMenu = bay.get_node("Inspector/AssemblyStages").get_popup()
	check("reuse.events", menu.visible and menu.item_count > 1, true)
	await press(KEY_ESCAPE)
	check("reuse.menu", not menu.visible and bay.inspector.assembly_id > 0, true)
	await press(KEY_ESCAPE)
	check("reuse.withdraw", bay.inspector.assembly_id == 0 and bay.ghosts.is_empty(), true)
	check("reuse.unchanged", store.bench.snapshot() == five, true)
	if not await _browse("place"):
		return
	await click(SHELF + "Collection/Row0")
	await click(SHELF + "Place")
	await click(INSPECT + "Below")
	await click("Workshop/Frame")
	await inspect("assembly_fitting")
	await click(INSPECT + "Commit")
	var seven := store.bench.snapshot()
	check("reuse.installed", seven.parts.size(), 7)
	check("reuse.order", store.bench.resolved().parts == Library._rocket(true).resolved().parts, true)
	check("reuse.meters", bay.stats.mass_kg, 30278.0)
	check("reuse.events_preserved", store.bench.item(7).stage == 0 and store.bench.item(5).stage == 1, true)
	check("reuse.ended", bay.inspector.assembly_id, 0)
	await click("Workshop/Undo")
	check("reuse.one_edit", store.bench.snapshot() == five, true)
	await click("Workshop/Redo")
	check("reuse.reapply", store.bench.snapshot() == seven, true)
	await click("Workshop/SaveDesign")
	await _save_state("reuse")


func _install() -> void:
	if not await _restore("installed"):
		return
	var seven := store.bench.snapshot()
	await click("Workshop/Horizontal")
	check("installed.other", store.bench.bay, "horizontal")
	await click("Nav/New")
	check("installed.blank", store.bench.selected, 0)
	if not await _browse("installed"):
		return
	check("installed.shared", shelf.selected_id > 0, true)
	await click(SHELF + "Place")
	check("installed.new_root", bay.inspector.assembly_id > 0 and not bay.get_node("Inspector/Commit").disabled, true)
	await click(INSPECT + "Commit")
	var other := store.bench.snapshot()
	check("installed.aircraft", other.bay, "horizontal")
	check("installed.pair", other.parts.size(), 2)
	await click("Workshop/Vertical")
	check("installed.rocket", store.bench.snapshot() == seven, true)
	if not await _browse("remove"):
		return
	await click(SHELF + "Collection/Row0")
	await click(SHELF + "Remove")
	await press(KEY_ESCAPE)
	check("remove.abort", shelf.visible and store.assembly_index().size() == 1, true)
	await click(SHELF + "Remove")
	await click(SHELF + "Confirm")
	check("remove.gone", store.assembly_index().size(), 0)
	await press(KEY_ESCAPE)
	check("remove.copies", not shelf.visible and store.bench.snapshot() == seven, true)
	await click("Workshop/Horizontal")
	check("remove.aircraft_copy", store.bench.snapshot() == other, true)
	await click("Workshop/Vertical")
	check("remove.mass", bay.stats.mass_kg, 30278.0)
	await _save_state("installed")


func _release() -> void:
	if not await _restore("release"):
		return
	check("release.archived", store.assembly_index().is_empty(), true)
	var plan := store.bench.snapshot()
	await click("Workshop/Fly")
	check("release.range", app.page, "Range")
	check("release.identical", line.blueprint() == plan, true)
	check("release.name", line.active().state.name, "Aster")
	check("release.mass", line.active().state.mass_kg, 30278.0)
	await click("Range/Power/Guide")
	await click("Range/Time/Speed0")
	await _jump("142")
	check("release.real", line.pieces().size(), 2)
	check("release.exact", line.current().events.any(func(e): return e.kind == "Separated" and e.time == 133.6), true)
	check("release.booster", line.pieces()[1].state.parts.any(func(p): return p.id == 7), true)
	check("release.capsule", line.active().state.parts.all(func(p): return p.id != 6 and p.id != 7), true)
	await click("Range/Flights")
	await click("Range/Report/Focus1")
	check("release.switch", line.focus, 1)
	await _save_state("release")


func _resume() -> void:
	if not await _restore("resume", "Range"):
		return
	check("resume.booster", line.focus, 1)
	await click("Range/Flights")
	await click("Range/Report/Focus0")
	check("resume.guided", line.computer().active(), true)
	await _jump("278")
	var active: Dictionary = line.active().state
	check("resume.vehicle", active.name, "Aster")
	check("resume.cutoff", line.computer().status, "Orbit established")
	check("resume.orbit", active.phase, "orbit")
	check("resume.height", absf(active.periapsis_m - 150000.0) < 100.0 and absf(active.apoapsis_m - 150000.0) < 100.0, true)
	print("ASSEMBLY parking orbit ", active.periapsis_m, " x ", active.apoapsis_m, " m, ", active.fuel_kg, " kg left")
	await click("Range/Map")
	await inspect("assembly_flight")
	await click("Nav/Save")
	await click("Nav/Backup")
	check("resume.backup", app.session.line.focus, 1)
	await click("Nav/Restore")
	check("resume.both", app.session.line.snapshot() == line.snapshot(), true)

extends "res://tests/load_paths/inspection.gd"
## Production scene input, Control properties and rendered selection marks.
## This replay does not exercise a screen reader.
const Reading = preload("res://client/load_paths/readout.gd")
const Sources = preload("res://client/load_paths/sources.gd")


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://load-access.json"
	root.add_child(app)
	await process_frame
	await _workshop()
	await _flight()
	print("DONE ", count)
	quit(1 if failed else 0)


func _check_row(tag: String, button: Button, reading: String, selected: bool) -> void:
	check(tag + ".name", button.accessibility_name, reading + (", selected" if selected else ""))
	var mark := button.get_node_or_null("Selection") as ColorRect
	check(tag + ".mark", mark != null and mark.is_visible_in_tree(), selected)
	if selected:
		check(tag + ".inset", mark != null and mark.mouse_filter == Control.MOUSE_FILTER_IGNORE
			and button.get_global_rect().encloses(mark.get_global_rect()), true)


func _hidden(tag: String, rows: Array) -> void:
	var stale := []
	for cells in rows:
		var button: Button = cells[0]
		if cells.any(func(cell): return cell.is_visible_in_tree()) or button.accessibility_name or button.has_focus():
			stale.append(button.name)
	check(tag, stale, [])


func _connections(tag: String, page, first: int, selected: int, kind: String) -> void:
	var model = page.model
	var shown: int = mini(4, model.chain.size() - 1 - first)
	for slot in shown:
		var n := first + slot
		var id: int = model.chain[n]
		var cells: Array = page._rows[slot]
		var row: Dictionary = model.joint(n)
		var value: String
		match model.mode:
			"impulse": value = Reading.units(Reading.F.norm(row.impulse_ns), "N·s")
			"share": value = Reading.units(row.load_n, "N")
			_: value = Reading.units(row.load_n, "N") if model.report.available else Reading.mass(row.branch_kg)
		var prefix := tag + "." + str(n)
		var part: String = model.parts[id].name
		var parent: int = model.chain[n + 1]
		_check_row(prefix, cells[0], "Inspect connection #%d to #%d, %s, %s %s" % [
			id, parent, part, kind, value], n == selected)
		check(prefix + ".visible", [cells.all(func(cell): return cell.is_visible_in_tree()),
			cells[1].text, cells[2].text, cells[3].text], [true, "#%d  →  #%d" % [id, parent], part, value])
	_hidden(tag + ".unused", page._rows.slice(shown))


func _forces(tag: String, page, part: int, chosen: String) -> void:
	var table = page.get_node("Sources")
	var owner: Dictionary = page.model.parts[part] if part else page.model.report
	var scope := "part #%d %s" % [part, owner.name] if part else "whole vehicle"
	for key in Loads.CHANNELS:
		var cells: Array = table._rows[key]
		var sample: Dictionary = owner.channels[key]
		var force := Reading.units(Reading.F.norm(sample.force_n), "N")
		var moment := Reading.units(Reading.F.norm(sample.moment_nm), "N·m")
		_check_row(tag + "." + key, cells[0], "Inspect %s, %s, force %s, moment %s" % [
			cells[1].text, scope, force, moment], key == chosen)
		check(tag + "." + key + ".values", [cells.all(func(cell): return cell.is_visible_in_tree()),
			cells[1].text, cells[2].text, cells[3].text], [true, Sources.NAMES[key], force, moment])
	check(tag + ".arrow", page.figure.load_arrow().vector, owner.channels[chosen].force_n)


func _capture_row(tag: String, button: Button) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await inspect(tag)
	var frame := root.get_texture().get_image()
	var mark := button.get_node_or_null("Selection") as ColorRect
	var distinct := false
	if mark and mark.is_visible_in_tree():
		var area := mark.get_global_rect()
		var middle := Vector2i(area.get_center())
		var beside := Vector2i(int(area.end.x) + 1, middle.y)
		distinct = frame.get_pixelv(middle).get_luminance() > frame.get_pixelv(beside).get_luminance()
	check(tag + ".stripe", distinct, true)


func _workshop() -> void:
	var initial: Dictionary = app.session.snapshot()
	await click("Workshop/Analysis")
	await click("Workshop/Overlay/Loads")
	var page = app.get_node(DESIGN)
	await click(DESIGN + "Next")
	await click(DESIGN + "Row0")
	check("workshop.stack", page.model.chain, [7, 6, 5, 4, 3, 1])
	check("workshop.focus", page.get_node("Row0").has_focus(), true)
	_connections("workshop.leaf", page, 0, 0, "branch mass")
	check("workshop.part_arrows", [page.get_node("Prev").accessibility_name,
		page.get_node("Next").accessibility_name], ["Previous part", "Next part"])
	check("workshop.paging", [page.get_node("Less").accessibility_name,
		page.get_node("More").accessibility_name], ["Previous connection page", "Next connection page"])
	await press(KEY_TAB)
	await press(KEY_ENTER)
	check("workshop.keyboard", page.model.cut_id(), 6)
	await click(DESIGN + "Row2")
	check("workshop.pointer", page.model.cut_id(), 5)
	await press(KEY_TAB)
	check("workshop.focus_only", page.get_node("Row3").has_focus(), true)
	_connections("workshop.ancestor", page, 0, 2, "branch mass")
	await _capture_row("load_access_stack", page.get_node("Row2"))
	await click(DESIGN + "More")
	check("workshop.fifth_cut", page.model.cut_id(), 3)
	_connections("workshop.fifth", page, 4, 4, "branch mass")
	await click(DESIGN + "Row0")
	await press(KEY_F1)
	_hidden("workshop.covered", page._rows)
	await press(KEY_F1)
	check("workshop.return_focus", page.get_node("Row0").has_focus(), true)
	_connections("workshop.resume", page, 4, 4, "branch mass")
	await click(DESIGN + "Less")
	check("workshop.return", page.model.cut_id(), 7)
	await click(DESIGN + "Next")
	check("workshop.root", page.model.id, 1)
	_hidden("workshop.empty", page._rows)
	await click(DESIGN + "Prev")
	await press(KEY_ESCAPE)
	_hidden("workshop.closed", page._rows)
	check("workshop.snapshot", app.session.snapshot() == initial, true)


func _flight() -> void:
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	await _open()
	var page = app.get_node(FLIGHT)
	_connections("flight.off", page, 0, 0, "branch mass")
	await click(FLIGHT + "Watch")
	await click(FLIGHT + "Full")
	await click(FLIGHT + "Stage")
	await _step("2.375")
	check("flight.clock", line.clock_s, 2.375)
	var frozen: Dictionary = app.session.snapshot()
	var observation := Loads.view(line.active())
	var controls: Dictionary = line.active().state.controls.duplicate(true)
	await click(FLIGHT + "Row1")
	await press(KEY_TAB)
	await press(KEY_ENTER)
	check("flight.keyboard", page.model.cut_id(), 5)
	check("flight.focus", page.get_node("Row2").has_focus(), true)
	_connections("flight.total", page, 0, 2, "whole joint")
	await click(FLIGHT + "Share")
	_connections("flight.share", page, 0, 2, "share from part #7")
	await click(FLIGHT + "Applied")
	_hidden("flight.covered", page._rows)
	await click(FLIGHT + "Sources/rcs")
	_forces("flight.pointer", page, 0, "rcs")
	await press(KEY_TAB)
	await press(KEY_ENTER)
	check("flight.aero_focus", page.get_node("Sources/aero").has_focus(), true)
	_forces("flight.vehicle", page, 0, "aero")
	await _capture_row("load_access_air", page.get_node("Sources/aero"))
	await click(FLIGHT + "Sources/Local")
	_forces("flight.engine", page, 7, "aero")
	await click(FLIGHT + "Prev")
	_forces("flight.tank", page, 6, "aero")
	await click(FLIGHT + "Sources/Whole")
	await click(FLIGHT + "Applied")
	_hidden("flight.sources_closed", page.get_node("Sources")._rows.values())
	_connections("flight.return", page, 0, 0, "share from part #6")
	await click(FLIGHT + "Total")
	_connections("flight.new_total", page, 0, 0, "whole joint")
	check("flight.paused", [line.clock_s, deck.rate, line.control_owner()], [2.375, 0.0, "manual"])
	check("flight.controls", line.active().state.controls == controls, true)
	check("flight.detached", Loads.view(line.active()) == observation, true)
	check("flight.snapshot", app.session.snapshot() == frozen, true)
	await click(FLIGHT + "Applied")
	await _step("0.125")
	check("flight.next_sample", page.model.report.sample_s, 2.5)
	_forces("flight.new_sample", page, 0, "aero")
	await click(FLIGHT + "Applied")
	await click(FLIGHT + "Cut")
	await click(FLIGHT + "Stage")
	var released: Dictionary = app.session.snapshot()
	await click(FLIGHT + "Impulse")
	check("release.mode", page.model.mode, "impulse")
	check("release.primary", page.model.chain, [4, 3, 1])
	_connections("release.impulse", page, 0, 0, "separation impulse")
	await _capture_row("load_access_release", page.get_node("Row0"))
	await _pick(page.figure, 1)
	_hidden("release.empty", page._rows)
	check("release.root", page.model.metrics()[0][0], "Release impulse")
	check("release.snapshot", app.session.snapshot() == released, true)
	await click(FLIGHT + "Back")

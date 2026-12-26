extends "res://tests/drafting_ui.gd"
## Real workshop controls, a detached site list and a host that can decline
## a selection. The fixture has no planet catalog or running flight.
const Review = preload("res://core/drafting/review.gd")
var options: Array[Dictionary] = []
var requested := []
var launches := []
var accept := true


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "SITE_UI." + id, "ok": ok, "actual": actual, "expected": expected}))


func _site(id: String, label: String, gravity: float, pressure: float, density: float) -> Dictionary:
	return {"key": {"system_id": "test", "version": 1, "body_id": id}, "label": label,
		"gravity_mps2": gravity, "pressure_pa": pressure, "density_kg_m3": density}


func _request(key: Dictionary) -> void:
	requested.append(key.duplicate(true))
	if accept:
		for site in options:
			if key == site.key:
				app.set_sites(options, site)
				break
	key.body_id = "detached"


func run() -> void:
	app = Builder.new()
	app.rollout.connect(func(blueprint): launches.append(blueprint))
	root.add_child(app)
	await process_frame
	app.present(store)
	await process_frame
	check("standalone", app.stats == Review.inspect(store.bench.resolved()), true)
	check("control", app.has_node("Site"), true)
	check("protocol", app.has_signal("site_requested"), true)
	check("inputs", app.has_method("set_sites"), true)
	check("analysis_caption", app.has_node("Overlay/Subtitle"), true)
	if not failed:
		await _exercise()
	print("DONE ", count)
	quit(1 if failed else 0)


func _exercise() -> void:
	check("standalone_hidden", app.get_node("Site").visible, false)
	var full_width: float = app.get_node("Title").size.x
	options = [_site("first", "Harbor", 9.375, 101325.0, 1.225),
		_site("second", "Basin", 1.5, 0.0, 0.0),
		_site("third", "Highland", 24.0, 34000.0, 0.245)]
	app.site_requested.connect(_request)
	var original: Dictionary = store.snapshot()
	var standard: Dictionary = app.stats
	var supplied := options.duplicate(true)
	app.set_sites(supplied, supplied[0])
	supplied[0].label = "Changed after presentation"
	supplied[1].gravity_mps2 = 42.0
	supplied[1].key.body_id = "changed"
	check("initial", app.stats == standard, true)
	check("label", app.get_node("Site").text.contains("Harbor"), true)
	_layout()
	await click("Site")
	check("selector", app.popup.mode, "Sites")
	check("inspect", store.snapshot() == original and requested.is_empty(), true)
	check("active", app.get_node("Overlay/Site0/State").text, "Selected")
	check("stable_title", app.get_node("Overlay/Site0/Name").text, "Harbor")
	check("gravity_label", app.get_node("Overlay/Site1/Gravity").text, "1.5 m/s²")
	check("pressure_label", app.get_node("Overlay/Site0/Pressure").text, "101.325 kPa")
	check("density_label", app.get_node("Overlay/Site0/Density").text, "1.225 kg/m³")
	check("airless_label", app.get_node("Overlay/Site1/Pressure").text, "0 Pa")
	check("preview_lift", app.get_node("Overlay/Site1/Ratio").text, "%.2f" % (480000.0 / (30278.0 * 1.5)))
	check("heavy_warning", app.get_node("Overlay/Site2/Note").text.contains("cannot lift"), true)
	await capture("site_ui_choices")
	await press(KEY_ESCAPE)
	check("dismiss", not app.popup.visible and requested.is_empty(), true)
	check("back_to_site", app.get_node("Site").has_focus(), true)
	accept = false
	await press(KEY_ENTER)
	check("keyboard_opens", app.popup.visible, true)
	if not app.popup.visible:
		await click("Site")
	check("selected_focus", app.get_node("Overlay/Site0").has_focus(), true)
	await press(KEY_TAB)
	await press(KEY_TAB)
	check("tab_to_card", app.get_node("Overlay/Site2").has_focus(), true)
	await press(KEY_ENTER)
	check("host_rejected", requested == [options[2].key] and app.stats == standard, true)
	if app.popup.visible:
		await click("Overlay/Close")
	check("no_optimistic_label", app.get_node("Site").text.contains("Harbor"), true)
	accept = true
	requested.clear()
	await click("Site")
	await click("Overlay/Site1")
	check("request", requested, [options[1].key])
	check("vacuum", app.stats.thrust_n, 480000.0)
	check("gravity", absf(app.stats.twr - 480000.0 / (30278.0 * 1.5)) < 1e-10, true)
	check("up_acceleration", absf(app.stats.up_mps2 - (480000.0 / 30278.0 - 1.5)) < 1e-10, true)
	check("next_event", absf(app.stats.stages[1].twr - 105000.0 / (7248.0 * 1.5)) < 1e-10, true)
	check("vacuum_budget_constant", app.stats.vacuum == standard.vacuum, true)
	check("vacuum_budget_display", app._metrics[2].text, "%.0f m/s" % standard.vacuum.dv_mps)
	check("vacuum_dv", app.stats.dv_mps > standard.dv_mps, true)
	check("unchanged", store.snapshot() == original, true)
	check("inspect_only", launches.is_empty(), true)
	await capture("site_ui_workshop")
	await click("Analysis")
	var heading := app.get_node("Overlay/Heading") as Label
	var font := heading.get_theme_font("font")
	var width := font.get_string_size(heading.text, HORIZONTAL_ALIGNMENT_LEFT, -1, heading.get_theme_font_size("font_size")).x
	check("estimate_heading_width", width <= heading.size.x, true)
	check("estimate_heading_clear", not heading.get_rect().intersects(app.get_node("Overlay/Loads").get_rect()), true)
	check("estimate_site", app.get_node("Overlay/Subtitle").text.contains("Basin"), true)
	check("estimate_pressure", app.get_node("Overlay/Subtitle").text.contains("0 Pa"), true)
	await capture("site_ui_estimates")
	await click("Overlay/Feeds")
	check("feeds_site", app.get_node("Overlay/Subtitle").text.contains("Basin"), true)
	await click("Overlay/NextPage")
	check("next_feed_site", app.get_node("Overlay/Subtitle").text.contains("Basin"), true)
	await click("Overlay/Back")
	check("still_vacuum", app.popup.record.thrust_n, 480000.0)
	await click("Overlay/Close")
	await click("Fly")
	check("one_click", launches == [store.bench.snapshot()], true)
	check("no_mutation", store.snapshot() == original, true)
	await _catalog()
	await _aircraft()
	await _pagination()
	app.set_sites([], {})
	check("no_sites", not app.get_node("Site").visible, true)
	check("legacy_width", app.get_node("Title").size.x, full_width)
	check("legacy_review", app.stats == Review.inspect(store.bench.resolved()), true)


func _layout() -> void:
	var rects: Array[Rect2] = []
	for key in ["Vertical", "Horizontal", "Title", "Undo", "Redo", "Files", "SaveDesign", "Resume", "Site", "Fly"]:
		var rect: Rect2 = app.get_node(key).get_rect()
		check("toolbar." + key, Rect2(14, 83, 1252, 55).encloses(rect)
			and rects.all(func(other): return not rect.intersects(other)), true)
		rects.append(rect)


func _catalog() -> void:
	await click("Browse/Sets")
	check("sets_site", app.get_node("Overlay/Subtitle").text.contains("Basin"), true)
	var motor: Dictionary = Library.Plan.Catalog.get_part("cinderleaf_160")
	var vacuum: float = motor.engine.thrust_n * 0.001
	# The common thrust unit is on the selector above the numeric grid.
	var deck := app.get_node("Overlay/DeckThrust") as Button
	var button := app.get_node("Overlay/cinderleaf_160") as Button
	check("sets_vacuum", button.text, "%.1f" % vacuum)
	check("sets_units", deck.text.contains("kN") and button.accessibility_name.contains("kN"), true)
	check("sets_pressure", app.get_node("Overlay/Subtitle").text.contains("0 Pa"), true)
	check("sets_methane_airless", app.get_node("Overlay/juniper_320").text, "864.0")
	check("sets_hydrogen_airless", app.get_node("Overlay/sundew_225").text, "180.0")
	await click("Overlay/VacuumIsp")
	check("sets_hydrogen_isp", app.get_node("Overlay/sundew_225").text, "458.9")
	await click("Overlay/DeckThrust")
	check("sets_deck_restored", app.get_node("Overlay/juniper_320").text, "864.0")
	await capture("site_ui_motors")
	await click("Overlay/cinderleaf_160")
	await click("Browse/Part2")
	check("part", app.shelf.picked, motor.id)
	check("row_static", app.get_node("Browse/Part2").subtitle.contains("%.1f kN" % vacuum), true)
	await click("Browse/Details")
	check("details_site", app.get_node("Overlay/Subtitle").text.contains("Basin"), true)
	var expected := "%.2f / %.2f kN" % [vacuum, vacuum]
	check("details_thrust", app.popup.get_children().any(func(node): return node is Label and node.text == expected), true)
	await click("Overlay/Close")
	var placement: Array = app.ghosts.duplicate(true)
	var text: String = app.get_node("Browse/Search").text
	await click("Site")
	await click("Overlay/Site0")
	check("preserve_search", app.get_node("Browse/Search").text, text)
	check("preserve_candidate", app.shelf.picked, motor.id)
	check("preserve_preview", app.ghosts == placement, true)
	check("changed_row", not app.get_node("Browse/Part2").subtitle.contains("%.1f kN" % vacuum), true)
	await click("Browse/Sets")
	check("sets_deck_site", app.get_node("Overlay/Subtitle").text.contains("Harbor"), true)
	check("sets_methane_sea", app.get_node("Overlay/juniper_320").text, "783.6")
	check("sets_hydrogen_sea", app.get_node("Overlay/sundew_225").text, "111.6")
	await click("Overlay/VacuumThrust")
	check("sets_vacuum_methane", app.get_node("Overlay/juniper_320").text, "864.0")
	check("sets_vacuum_hydrogen", app.get_node("Overlay/sundew_225").text, "180.0")
	await click("Overlay/Close")


func _aircraft() -> void:
	await click("Files")
	await click("Overlay/Swift")
	check("example", store.bench.bay, "horizontal")
	var sea: Dictionary = app.stats
	check("air_breathing", sea.engines, 1)
	var original: Dictionary = store.snapshot()
	await click("Site")
	await click("Overlay/Site1")
	check("dry_jet", app.stats.engines, 0)
	check("airless_flow", app.stats.flow_kg_s, 0.0)
	check("airless_lift", app.stats.up_mps2, -1.5)
	check("jet_warning", not app.stats.problems.is_empty(), true)
	check("advisory", not app.get_node("Fly").disabled, true)
	await click("Fly")
	check("airless_rollout", launches.size() == 2 and launches.back() == store.bench.snapshot(), true)
	await click("Site")
	await click("Overlay/Site2")
	var thin: float = app.stats.thrust_n
	check("thin_air", thin > 0.0 and thin < sea.thrust_n, true)
	check("jet_library", store.snapshot() == original, true)
	var dense := options[2].duplicate(true)
	dense.density_kg_m3 = 1.225
	var changed := options.duplicate(true)
	changed[2] = dense
	app.set_sites(changed, dense)
	check("density_effect", app.stats.thrust_n > thin, true)


func _pagination() -> void:
	var extra := _site("fourth", "Harbor", 0.0, 613.25, 0.0201)
	extra.key.system_id = "foreign"
	extra.key.version = 9
	options.append(extra)
	app.set_sites(options, options[0])
	await click("Site")
	check("multiple_labels", app.get_node("Overlay/Site0/Name").text.contains("first"), true)
	await click("Overlay/NextPage")
	check("second_page", app.get_node("Overlay/Site3/Name").text.contains("foreign"), true)
	check("zero_gravity", app.get_node("Overlay/Site3/Ratio").text, "—")
	check("thin_pressure", app.get_node("Overlay/Site3/Pressure").text, "613.25 Pa")
	await click("Overlay/Site3")
	check("complete_key", requested.back(), extra.key)
	check("selected_freefall", app.stats.twr, null)
	check("still_can_roll", not app.get_node("Fly").disabled, true)
	await click("Site")
	check("selected_page", app.get_node("Overlay/Site3/State").text, "Selected")
	await click("Overlay/PrevPage")
	check("back_to_start", app.has_node("Overlay/Site0"), true)
	await click("Overlay/Close")
	check("closed", not app.popup.visible, true)

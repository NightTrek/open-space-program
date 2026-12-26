extends "res://tests/drafting/site.gd"
## Detached site readings and real keyboard, map and compass events.
const Angles = preload("res://client/drafting/pad_angles.gd")
const REFERENCE := {"lat_rad":0.0, "lon_rad":0.0, "azimuth_rad":PI/2}
var selected := {}
var changes := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id":"PAD_UI." + id, "ok":ok, "actual":actual, "expected":expected}))


func run() -> void:
	app = Builder.new()
	app.rollout.connect(func(blueprint): launches.append(blueprint))
	root.add_child(app)
	await process_frame
	app.present(store)
	options = [_site("first", "Harbor", 9.375, 101325.0, 1.225),
		_site("second", "Basin", 1.5, 0.0, 0.0),
		_site("third", "Highland", 24.0, 34000.0, 0.245),
		_site("fourth", "Harbor", 1.12, 0.0, 0.0)]
	selected = options[0].duplicate(true)
	selected.pad = REFERENCE.duplicate()
	app.set_sites(options, selected)
	await process_frame
	await click("Site")
	check("selector", app.has_node("Overlay/Site0"), true)
	check("entry", app.has_node("Overlay/EditPad"), true)
	check("protocol", app.has_signal("pad_requested"), true)
	if not failed:
		app.pad_requested.connect(_commit)
		app.site_requested.connect(_choose)
		_numbers()
		await _keyboard()
		await _invalid()
		await _pointer()
		await _pages()
		await _host()
	print("DONE ", count)
	quit(1 if failed else 0)


func _commit(key: Dictionary, pad: Dictionary) -> void:
	changes.append({"key":key.duplicate(), "pad":pad.duplicate()})
	if accept and key == selected.key:
		selected.pad = pad.duplicate()
	key.body_id = "detached"
	pad.lat_rad = 7.0
	app.set_sites(options, selected)


func _choose(key: Dictionary) -> void:
	requested.append(key.duplicate())
	if key != selected.key:
		for item in options:
			if item.key == key:
				selected = item.duplicate(true)
				selected.pad = REFERENCE.duplicate()
	app.set_sites(options, selected)


func _numbers() -> void:
	for row in [["lat", "91", "90", "0", 0], ["nan", "0", "nan", "0", 1],
			["negative", "-90.001", "0", "0", 0], ["radius", "3km", "0", "0", 0],
			["missing", "", "1", "98", 0], ["empty", "-4", "0", " ", 2],
			["extra", ".2", "1.5.0", "3", 1], ["inf", "0", "0", "INF", 2]]:
		var bad := Angles.read(row.slice(1, 4), {})
		check("angles." + row[0], bad.get("index"), row[4])
	for row in [["wrap", "1.5", "240", "480", 1.5, -120.0, 120.0],
			["negative", " −3.5° ", "-610", "-80", -3.5, 110.0, 280.0],
			["polar", "-90", "85", "0", -90.0, 0.0, 0.0],
			["north", "90", "-170", "45", 90.0, 0.0, 45.0],
			["turn", "2e1", "-540", "-720", 20.0, -180.0, 0.0],
			["date", "0", "180", "360", 0.0, -180.0, 0.0]]:
		var expected := {"lat_rad":deg_to_rad(row[4]), "lon_rad":deg_to_rad(row[5]), "azimuth_rad":deg_to_rad(row[6])}
		check("coordinates." + row[0], Angles.read(row.slice(1, 4), {}).get("pad"), expected)
	var prior := {"lat_rad":3.987532e-15, "lon_rad":-2.758325497832387, "azimuth_rad":2.839657389428}
	var fields := []
	for key in Angles.KEYS:
		fields.append(Angles.degrees(rad_to_deg(prior[key])))
	check("angles.identity", Angles.read(fields, prior).pad, prior)
	fields[1] = "45"
	var next := prior.duplicate()
	next.lon_rad = PI/4
	check("angles.changed_one", Angles.read(fields, prior).pad, next)


func _keyboard() -> void:
	var original: Dictionary = store.snapshot()
	var stats: Dictionary = app.stats
	check("first_card", app.get_node("Overlay/Site0").has_focus(), true)
	await capture("pad_ui_selector")
	for i in 3:
		await press(KEY_TAB)
	check("tab_to_edit", app.get_node("Overlay/EditPad").has_focus(), true)
	await press(KEY_ENTER)
	check("edit", app.popup.mode, "Pad")
	if app.popup.mode != "Pad":
		await click("Overlay/EditPad")
	check("initial_focus", app.get_node("Overlay/Pad/Latitude").has_focus(), true)
	check("distinguish", app.get_node("Overlay/Subtitle").text.contains("first"), true)
	app.get_node("Overlay/Pad/Apply").grab_focus()
	await press(KEY_DOWN)
	check("bottom_focus", app.get_node("Overlay/Close").has_focus(), true)
	await press(KEY_UP)
	check("top_focus", app.get_node("Overlay/Pad/Apply").has_focus(), true)
	await press(KEY_UP)
	check("field_focus", app.get_node("Overlay/Pad/Bearing").has_focus(), true)
	check("initial_bearing", app.get_node("Overlay/Pad/Bearing").text, "90")
	check("vertical", app.get_node("Overlay/Pad/Feedback").text.contains("rocket"), true)
	await text_in("Overlay/Pad/Latitude", "37.125")
	await press(KEY_ENTER)
	check("next", app.get_node("Overlay/Pad/Longitude").has_focus(), true)
	await text_in("Overlay/Pad/Longitude", "-122.375")
	await press(KEY_TAB)
	check("bearing_focus", app.get_node("Overlay/Pad/Bearing").has_focus(), true)
	await text_in("Overlay/Pad/Bearing", "-45")
	check("preview", app.get_node("Overlay/Pad/Preview").text, "37.125°N   ·   122.375°W   ·   315° true")
	check("draft", changes.is_empty() and selected.pad == REFERENCE and launches.is_empty(), true)
	await capture("pad_ui_draft")
	await press(KEY_ENTER)
	check("apply_focus", app.get_node("Overlay/Pad/Apply").has_focus(), true)
	check("explicit", changes.is_empty(), true)
	await press(KEY_ENTER)
	check("applied", changes.size(), 1)
	if changes.is_empty():
		await click("Overlay/Pad/Apply")
	check("full_key", changes[0].key, options[0].key)
	check("radians", changes[0].pad, {"lat_rad":deg_to_rad(37.125), "lon_rad":deg_to_rad(-122.375), "azimuth_rad":deg_to_rad(315.0)})
	check("detached", selected.pad, changes[0].pad)
	check("focus_restored", app.get_node("Site").has_focus(), true)
	check("status", app.get_node("Site").tooltip_text.contains("122.375°W"), true)
	check("inspection", launches.is_empty() and requested.is_empty(), true)
	check("vehicle", store.snapshot() == original and app.stats == stats, true)
	await click("Site")
	check("footer", app.get_node("Overlay/SitePoint").text.contains("315° true"), true)
	await click("Overlay/EditPad")
	await click("Overlay/Pad/Reference")
	check("reset_preview", app.get_node("Overlay/Pad/Preview").text, Angles.summary(REFERENCE))
	check("reset_uncommitted", changes.size(), 1)
	await click("Overlay/Pad/Cancel")
	check("cancel_back", app.popup.mode, "Sites")
	check("cancel_focus", app.get_node("Overlay/EditPad").has_focus(), true)
	await press(KEY_ENTER)
	check("unchanged", app.get_node("Overlay/Pad/Longitude").text, "-122.375")
	await text_in("Overlay/Pad/Bearing", "181.25")
	await press(KEY_ESCAPE)
	check("escape_back", app.popup.mode == "Sites" and app.popup.visible, true)
	check("no_extra", changes.size(), 1)


func _invalid() -> void:
	await click("Overlay/EditPad")
	await text_in("Overlay/Pad/Latitude", "91")
	check("latitude_rejected", app.get_node("Overlay/Pad/Apply").disabled, true)
	check("latitude_issue", app.get_node("Overlay/Pad/Feedback").text.contains("−90°"), true)
	await text_in("Overlay/Pad/Latitude", "90")
	check("polar_message", app.get_node("Overlay/Pad/Feedback").text.contains("zero meridian"), true)
	check("polar_preview", app.get_node("Overlay/Pad/Preview").text.contains("90°N   ·   0°"), true)
	await text_in("Overlay/Pad/Longitude", "-")
	check("missing_rejected", app.get_node("Overlay/Pad/Apply").disabled, true)
	await text_in("Overlay/Pad/Longitude", "735")
	check("longitude_accepted", app.get_node("Overlay/Pad/Apply").disabled, false)
	await text_in("Overlay/Pad/Bearing", "???")
	check("bearing_rejected", app.get_node("Overlay/Pad/Apply").disabled, true)
	await press(KEY_ENTER)
	check("no_invalid_commit", changes.size(), 1)
	await text_in("Overlay/Pad/Bearing", "930")
	check("bearing_accepted", app.get_node("Overlay/Pad/Apply").disabled, false)
	await capture("pad_ui_pole")
	await click("Overlay/Pad/Apply")
	check("polar", selected.pad, {"lat_rad":PI/2, "lon_rad":0.0, "azimuth_rad":deg_to_rad(210.0)})


func _point(path: String, local: Vector2, drag := Vector2.INF) -> void:
	var start: Vector2 = app.get_node(path).global_position
	for down in [true, false]:
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.position = start + (local if down or drag == Vector2.INF else drag)
		button.pressed = down
		root.push_input(button, true)
		await process_frame
		if down and drag != Vector2.INF:
			var move := InputEventMouseMotion.new()
			move.position = start + drag
			move.relative = drag - local
			move.button_mask = MOUSE_BUTTON_MASK_LEFT
			root.push_input(move, true)
			await process_frame


func _pointer() -> void:
	await click("Site")
	await click("Overlay/EditPad")
	await _point("Overlay/Pad/Map", Vector2(178, 115), Vector2(249, 150.5))
	check("drag_latitude", app.get_node("Overlay/Pad/Latitude").text, "-45")
	check("drag_longitude", app.get_node("Overlay/Pad/Longitude").text, "90")
	await _point("Overlay/Pad/Compass", Vector2(128, 110))
	check("east", app.get_node("Overlay/Pad/Bearing").text, "90")
	await _point("Overlay/Pad/Compass", Vector2(128, 110), Vector2(88, 65))
	check("north", app.get_node("Overlay/Pad/Bearing").text, "0")
	check("no_drag_commit", changes.size(), 2)
	await click("Overlay/Pad/Apply")
	check("manual_map", selected.pad, {"lat_rad":-PI/4, "lon_rad":PI/2, "azimuth_rad":0.0})
	await click("Site")
	await click("Overlay/Site0")
	check("reselect", selected.pad.azimuth_rad, 0.0)
	check("no_rollout", launches.is_empty(), true)


func _pages() -> void:
	await click("Site")
	var panel: Control = app.get_node("Overlay")
	var edit: Control = panel.get_node("EditPad")
	check("card_gap", not edit.get_rect().intersects(panel.get_node("Site2").get_rect()), true)
	check("page_gap", not edit.get_rect().intersects(panel.get_node("NextPage").get_rect()), true)
	await click("Overlay/NextPage")
	var origin := panel.get_node_or_null("SiteOrigin") as Label
	check("off_page_body", origin != null and origin.text.contains("first"), true)
	check("different_page", panel.has_node("Site3") and not panel.has_node("Site0"), true)
	await click("Overlay/EditPad")
	check("same_body", panel.get_node("Pad/Preview").text.contains("45°S"), true)
	await click("Overlay/Pad/Cancel")
	check("page_remembered", panel.has_node("Site3") and not panel.has_node("Site0"), true)
	await click("Overlay/Site3")
	check("different_key", selected.key, options[3].key)
	check("reference", selected.pad, REFERENCE)
	await click("Site")
	check("active_page", panel.has_node("Site3"), true)
	await click("Overlay/EditPad")
	check("other_identity", panel.get_node("Subtitle").text.contains("fourth"), true)
	await text_in("Overlay/Pad/Latitude", "-12.75")
	await click("Overlay/Pad/Apply")
	check("complete_key", changes.back().key, options[3].key)
	check("other_point", selected.pad.lat_rad, deg_to_rad(-12.75))
	await click("Site")
	await click("Overlay/EditPad")
	await click("Overlay/Pad/Reference")
	await click("Overlay/Pad/Apply")
	check("accepted_reset", selected.pad, REFERENCE)


func _host() -> void:
	accept = false
	await click("Site")
	await click("Overlay/EditPad")
	await text_in("Overlay/Pad/Latitude", "43")
	await click("Overlay/Pad/Apply")
	check("refused", selected.pad, REFERENCE)
	check("refused_ui", app.get_node("Site").tooltip_text.contains(Angles.summary(REFERENCE)), true)
	check("rejected_no_launch", launches.is_empty(), true)
	await click("Files")
	await click("Overlay/Swift")
	await click("Site")
	await click("Overlay/EditPad")
	check("plane", app.get_node("Overlay/Pad/Feedback").text.contains("aircraft"), true)
	var previous := changes.size()
	await text_in("Overlay/Pad/Bearing", "-23.5")
	await click("Overlay/Close")
	check("close", changes.size(), previous)
	await click("Site")
	await click("Overlay/EditPad")
	var supplied: Dictionary = options[0].duplicate(true)
	app.set_sites(options, supplied)
	check("host_rebind", app.popup.visible, false)
	check("stale_draft", changes.size(), previous)
	await click("Site")
	check("legacy", app.has_node("Overlay/EditPad"), false)
	await click("Overlay/Close")
	await click("Fly")
	check("explicit_rollout", launches == [store.bench.snapshot()], true)

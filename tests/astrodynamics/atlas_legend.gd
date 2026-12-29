extends "res://tests/astrodynamics/atlas_selection.gd"
## Inspect the source of the amber path before and after adopting a transfer.
## A second rollout keeps all three legend columns in use on the same map.
const DESCRIPTION := {
	"": "",
	"Proposal": "Transfer proposal shown. Schedule unchanged.",
	"Schedule": "Scheduled burns shown.",
}
const AMBER := Color("ffbf72")
const COAST := Color("78f3cd")
const FLIGHTS := Color("c599ff")


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("legend." + id, actual, expected)


func _key(tag: String, title: String) -> void:
	var roles := []
	for row in atlas.rows:
		if row.role not in roles:
			roles.append(row.role)
	check(tag + ".roles", roles, ["peer", "coast", "plan"] if title else ["peer", "coast"])
	check(tag + ".offer", not atlas.solution.is_empty(), title == "Proposal")
	check(tag + ".description", atlas.plot.accessibility_description, DESCRIPTION[title])
	check(tag + ".plot", atlas.plot.is_visible_in_tree() and atlas.plot.focus_mode == Control.FOCUS_NONE
		and atlas.plot.size == Vector2(900, 500) and not atlas.working(), true)
	_passive(tag)


# Rasterize the expected word independently. Compare opaque letter strokes
# only, since the stars behind the antialiased edges vary with the camera.
func _letters(image: Image, at: Vector2i, title: String, tint: Color) -> bool:
	var sample := SubViewport.new()
	sample.size = Vector2i(71, 24)
	sample.transparent_bg = true
	sample.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var ink := Control.new()
	ink.size = Vector2(sample.size)
	ink.draw.connect(func(): ink.draw_string(ThemeDB.fallback_font, Vector2(0, 16), title,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13))
	sample.add_child(ink)
	root.add_child(sample)
	await process_frame
	await RenderingServer.frame_post_draw
	var mask := sample.get_texture().get_image()
	sample.free()
	var strokes := 0
	for y in mask.get_height():
		for x in mask.get_width():
			if mask.get_pixel(x, y).a8 == 255:
				strokes += 1
				if image.get_pixelv(at + Vector2i(x, y)).to_rgba32() != tint.to_rgba32():
					return false
	return strokes > 0


func _picture(tag: String, title: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("render." + tag, image.save_png("res://reports/atlas_legend_" + tag + ".png"), OK)
	# The rightmost word starts 75 px from the edge. Each preceding
	# word has 95 px minus 24 px for the following line sample.
	var at := Vector2i(atlas.plot.get_global_rect().end) - Vector2i(170, 32)
	var keys := [FLIGHTS, AMBER, COAST] if title else [FLIGHTS, COAST]
	for i in keys.size():
		var swatch := at + Vector2i(95 * (1 - i) - 15, 12)
		check(tag + ".swatch." + str(i), image.get_pixelv(swatch).to_html(), keys[i].to_html())
	var correct := await _letters(image, at, title if title else "Coast", keys[1])
	check(tag + ".letters", correct, true)


func _journey() -> void:
	await _parking()
	if failed:
		return
	var ship: Dictionary = line.active().snapshot()
	await click("Nav/Workshop")
	await click("AssemblyFloor/Toolbar/Fly")
	await click("Range/Flights")
	await click("Range/Report/Focus0")
	check("fleet", line.flights.size() == 2 and line.selected == 0 and line.active().snapshot() == ship, true)
	flight = app.session.snapshot().duplicate(true)
	if failed or not await _chart("entry"):
		return
	atlas.advance.connect(func(_delay): commands.append("advance"))
	atlas.play_requested.connect(func(_play): commands.append("clock"))
	atlas.plan_requested.connect(func(_epoch, _peer): commands.append("draft"))
	for text in ["Flights", "Coast", "Proposal", "Schedule"]:
		var extent := ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
		check("fit." + text, extent.x <= 95 - 24 and extent.y <= 24, true)
	await click(PANEL + "Transfer")
	_key("coast", "")
	await _picture("coast", "")
	await click(PANEL + "Find")
	offer = atlas.solution.duplicate(true)
	check("skein", offer.get("destination") == "skein" and not offer.finite and offer.nodes.size() == 2, true)
	_key("estimate", "Proposal")
	await _picture("estimate", "Proposal")

	# A cancelled rehearsal leaves the original estimate on screen.
	_tap(PANEL + "Refine")
	check("started", atlas.working(), true)
	_tap(PANEL + "Refine")
	await process_frame
	check("cancelled", atlas.solution == offer and atlas.warning == "Rehearsal cancelled.", true)
	_key("cancel", "Proposal")
	await click(PANEL + "Refine")
	while atlas.working():
		await process_frame
	check("measured", atlas.solution.get("finite", false) and atlas.proposed.burns.size() == 2, true)
	_key("rehearsal", "Proposal")
	await click(PANEL + "Review")
	planner = deck.get_node_or_null("Planner")
	await _wait()
	check("review", planner and planner.visible and planner.solution == atlas.solution, true)
	if not planner or not planner.visible:
		return
	_passive("review")
	var actions := []
	planner.command_requested.connect(func(action, _args): actions.append(action))
	await _desk("UsePair")
	schedule = line.burns().snapshot()
	check("adopted", schedule.nodes.size() == 2 and schedule.status == "Draft" and not line.burns().active(), true)
	check("vehicle", line.active().snapshot() == ship, true)
	flight = app.session.snapshot().duplicate(true)
	await press(KEY_ESCAPE)
	if not await _chart("back"):
		return
	_key("saved", "Schedule")
	await _picture("saved", "Schedule")

	# A different transfer takes precedence over the unarmed Skein pair.
	# Changing its departure field must restore the original schedule key.
	if not await _target_orra():
		return
	await click(PANEL + "Find")
	check("orra", atlas.solution.get("destination") == "orra" and atlas.proposed.burns.size() == 3, true)
	_key("replacement", "Proposal")
	if not await _replace("departure", PANEL + "Earliest", "1"):
		return
	await press(KEY_ENTER)
	_key("cleared", "Schedule")
	check("actions", actions, ["replace"])

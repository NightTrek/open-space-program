extends "res://tests/sandbox/orbit_overview.gd"
## Hold each apsis at the same pixel just before and through a real passage.
## The cue changes what the pilot sees. Release still picks the live event.
const Legend = preload("res://client/projection/legend.gd")
const CUE := "Next pass. Release here to pin it."
var _craft
var _queue: Dictionary


func _held(mark: Button, box: Rect2) -> bool:
	return mark.is_visible_in_tree() and mark.is_hovered() and mark.is_pressed() and not mark.disabled \
		and root.gui_get_hovered_control() == mark and mark.get_global_rect() == box \
		and box.size == Vector2(48, 34) and not chart.pinned and chart._ship == _craft


# Stop at the requested physics sample before waiting for a draw. A slow
# display can otherwise advance several physics frames between pictures.
func _coast(frames: int, mark: Button, box: Rect2) -> bool:
	var tick: int = _craft.state.tick
	await physics_frame
	_key_now(KEY_SPACE)
	var stable := true
	for i in frames:
		await physics_frame
		stable = stable and deck.rate == 1.0 and _held(mark, box)
	_key_now(KEY_SPACE)
	await process_frame
	await process_frame
	return stable and _held(mark, box) and deck.rate == 0.0 and not deck.busy() \
		and _craft.state.tick == tick + 2 * frames and chart.pass_index == 0.0


func _spoken(mark: Button, id: String, rolled: bool) -> bool:
	var row: Dictionary = chart.markers[id]
	var delay: String = view.get_node("Events").delay_text.call(row.time_s)
	var text := mark.accessibility_description
	var cue := text.count(CUE) == 1 if rolled else mark.text == id and "Next pass" not in text and "Release here" not in text
	return cue and mark.accessibility_name == Legend.NAMES[id] and delay in text \
		and "altitude" in text and Legend.distance(row.altitude_m) in text


func _ink(box: Rect2, save: String) -> Array[Vector2i]:
	var pixels: Array[Vector2i] = []
	if DisplayServer.get_name() == "headless":
		return pixels
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if save:
		check("render." + save, image.save_png("res://reports/" + save + ".png"), OK)
	# Use the same light-ink distinction as drafting_ui. Compare stroke
	# locations, so a background change alone cannot stand in for text.
	var area := Rect2i(box)
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if image.get_pixel(x, y).get_luminance() > 0.51:
				pixels.append(Vector2i(x, y))
	return pixels


func _release(point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = false
	root.push_input(event, true)


func _trial(id: String, crossing: bool, drag := false) -> void:
	var tag := "event_pass." + id.to_lower() + (".cross" if crossing else ".near")
	if drag:
		tag += ".drag"
	var mark: Button = view.get_node("Events/" + id)
	var box := mark.get_global_rect()
	var pixel := box.get_center()
	await _point(pixel)
	var calls := [0]
	var record := func(): calls[0] += 1
	mark.pressed.connect(record)
	var initial: Dictionary = app.session.snapshot().duplicate(true)
	var stage: int = _craft.state.stage
	var tick: int = _craft.state.tick
	await _mouse(pixel, true)
	check(tag + ".down", _held(mark, box) and _spoken(mark, id, false)
		and calls[0] == 0 and app.session.snapshot() == initial, true)

	# Adjacent half-second holds straddle the solved epoch only on the
	# second try. Take the two pictures one physics frame apart.
	check(tag + ".lead", await _coast(15, mark, box), true)
	var first: float = chart.coast.epoch_s + chart.markers[id].time_s
	var period: float = chart.coast.period_s
	check(tag + ".before", first > chart.coast.epoch_s and _spoken(mark, id, false), true)
	var save := "event_pass_" + id.to_lower() if crossing and not drag else ""
	var before := await _ink(box, save + "_before" if save else "")
	check(tag + ".step", await _coast(1, mark, box), true)
	var current: float = chart.coast.epoch_s + chart.markers[id].time_s
	check(tag + ".pass", [chart.coast.epoch_s > first, current > first + period / 2.0], [crossing, crossing])
	check(tag + ".cue", _spoken(mark, id, crossing), true)
	var after := await _ink(box, save + "_after" if save else "")
	if DisplayServer.get_name() != "headless":
		var visible := after.any(func(at): return at not in before) if crossing else before == after
		check(tag + ".ink", not before.is_empty() and visible, true)
	var steady := await _coast(14, mark, box)
	check(tag + ".hold", steady and _spoken(mark, id, crossing)
		and calls[0] == 0 and _craft.state.tick == tick + 60, true)

	var at_up: Dictionary = app.session.snapshot().duplicate(true)
	if drag:
		var away: Vector2 = view.plot_rect.get_center()
		# Keep the same left press and paused solve through both exits.
		# Locate the new word above the original AP strokes. The outer
		# rim can change as the pointer leaves, even without a cue.
		var upper := after.filter(func(at): return not before.is_empty() and at.y < before[0].y)
		for step: String in ["outside", "reenter", "leave"]:
			var inside := step == "reenter"
			if inside:
				await _move(pixel, pixel - away)
			else:
				await _move(away, away - pixel)
			var hit := _held(mark, box) if inside else mark.is_visible_in_tree() \
				and mark.get_global_rect() == box and not mark._has_point(away - box.position)
			check(tag + "." + step, hit and _spoken(mark, id, inside) and calls[0] == 0 and not chart.pinned
				and deck.rate == 0.0 and _craft.state.tick == tick + 60 and app.session.snapshot() == at_up, true)
			if DisplayServer.get_name() != "headless":
				var ink := await _ink(box, "")
				var ordinary := before.any(func(at): return at in ink) and not upper.any(func(at): return at in ink)
				var returned := not upper.is_empty() and ink == after
				check(tag + "." + step + ".ink", returned if inside else ordinary, true)
		_release(away)
		check(tag + ".cancel", not mark.is_pressed() and not chart.pinned and calls[0] == 0
			and _spoken(mark, id, false) and app.session.snapshot() == at_up, true)
		await _point(pixel)
		await _mouse(pixel, true)
		check(tag + ".fresh", _held(mark, box) and _spoken(mark, id, false), true)
	var sample: Dictionary = chart.coast.events[id].duplicate(true)
	_release(pixel)
	# No intervening idle update, even while the forecast is paused.
	check(tag + ".release", not mark.is_pressed() and _spoken(mark, id, false)
		and "Pinned" in mark.accessibility_description and app.session.snapshot() == at_up, true)
	check(tag + ".pin", calls[0] == 1 and sample.time_s > 0.0 and chart.pinned and chart.probe == sample
		and view.get_node("Events").event_at_pin() == id, true)
	await process_frame
	await process_frame
	mark.pressed.disconnect(record)
	var fleet = app.session.line
	check(tag + ".safe", calls[0] == 1 and chart.probe == sample and app.session.snapshot() == at_up
		and fleet.active() == _craft and _craft.state.stage == stage and fleet.burns().snapshot() == _queue
		and not fleet.burns().active() and not deck.pages.current and deck.rate == 0.0, true)
	await click(WIDE + "Clear")


func _approach(id: String, lead: float) -> bool:
	var epoch: float = chart.coast.epoch_s + chart.markers[id].time_s
	return await _advance(floorf((epoch - lead) * _craft.state.hz) / _craft.state.hz)


func run() -> void:
	check("event_pass.scene", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = "user://event-pass-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute("res://reports")
	await click("AssemblyFloor/Toolbar/Fly")
	deck = app.panels.Range
	chart = deck.chart
	view = app.get_node(WIDE.trim_suffix("/"))
	await click(OUT + "Guide")
	await click(TOP + "Pause")
	check("event_pass.guide", await _advance(366.0), true)
	await press(KEY_M)
	await process_frame
	_craft = app.session.line.active()
	_queue = app.session.line.burns().snapshot().duplicate(true)
	check("event_pass.orbit", [_craft.state.name, _craft.state.phase, _craft.state.hz, chart.coast.epoch_s,
		chart.markers.has_all(["AP", "PE"]), chart.tracking, chart.zoom, deck.rate],
		["Spire", "orbit", 120, 366.0, true, false, 1.0, 0.0])
	for id in ["AP", "PE"]:
		check("event_pass.approach." + id, await _approach(id, 0.75), true)
		await _trial(id, false)
		await _trial(id, true)
	# On the next orbit, an off-target release cancels the rolled AP.
	check("event_pass.return", await _approach("AP", 0.25), true)
	await _trial("AP", true, true)
	print("DONE ", count)
	quit(1 if failed else 0)

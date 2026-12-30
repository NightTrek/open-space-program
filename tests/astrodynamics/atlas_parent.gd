extends "res://tests/astrodynamics/orbital_atlas.gd"
## A short scheduled burn projects onto Vela and Skein in All worlds.
## Keep the pointer fixed while the first click changes the inspected epoch.
const Reference = preload("res://core/astrodynamics/reference.gd")
const CLOCK := 420.0
const PIN := 420.125
const BURN := 180.0
const DOT := Vector2(450, 112) # chart coordinates
var actor: Craft
var schedule := Queue.new()
var before := []
var picker: OptionButton
var edges := []


func _settle() -> void:
	await process_frame
	if DisplayServer.get_name() == "headless":
		await process_frame
	else:
		await RenderingServer.frame_post_draw


func _intact() -> bool:
	return before == [actor.snapshot(), schedule.snapshot()] and receipts.is_empty() \
		and atlas.ship == actor and actor.solved_epoch_s() == CLOCK and not atlas.running \
		and atlas.clock_s == CLOCK and atlas.coast.world_s == CLOCK and atlas.coast.pending_s == 0.0 \
		and atlas._queue == schedule and not schedule.active() and atlas.reading.nodes == before[1].nodes \
		and atlas.plot.burn_label == "Schedule" and atlas.proposed.burns.size() == 1 \
		and atlas.pinned and atlas.delay_s() == atlas.cursor_s and atlas.span_s == 6400.125 \
		and atlas.target_index == -1 and atlas.solution.is_empty() and atlas.warning.is_empty()


func _view() -> Array:
	return [atlas.frame_mode, atlas.focus_id, atlas.target_id, picker.get_selected_metadata(),
		atlas.cursor_s, atlas.console.section]


func _body(id: String) -> Dictionary:
	return atlas.plot.bodies.filter(func(b): return b.id == id).front()


func _name_box(id: String) -> Rect2:
	for hit in atlas.plot._ink._hits:
		if hit.key is String and hit.key == id:
			return hit.rect
	return Rect2()


func _under(p: Vector2) -> Array:
	var front := []
	for body in atlas.plot.bodies:
		if p.distance_to(body.at) <= maxf(10.0, body.radius - 6.0):
			front.push_front(body.id)
	return front


func _shared(id: String, wanted: String, reverse_depth: bool) -> void:
	var ink = atlas.plot._ink
	var planet := _body("vela")
	var moon := _body("skein")
	var delta: Vector2 = moon.at - planet.at
	var front := ["vela", "skein"] if reverse_depth else ["skein", "vela"]
	check(id + ".geometry", ink._overview and planet.at.round() == DOT and moon.at.round() == DOT \
		and planet.epoch_s == CLOCK + atlas.cursor_s and moon.epoch_s == planet.epoch_s \
		and _under(DOT) == front and (planet.z > moon.z) == reverse_depth \
		and _name_box("vela").has_area() and _name_box("skein").has_area() == (wanted == "skein") \
		and ink.pick(DOT, false) == null and ink.diamond_time(DOT) == BURN and atlas.plot._nearest(DOT) == BURN, true)
	# Probe the subpixel crescents of the two ten-pixel disks directly.
	var mid: Vector2 = (planet.at + moon.at) * 0.5
	var left := mid - delta.normalized() * 10.0
	var right := mid + delta.normalized() * 10.0
	check(id + ".rims", _under(left) == ["vela"] and _under(right) == ["skein"] \
		and ink.pick(left, false) == null and ink.pick(right, false) == null \
		and ink.pick(left) == "vela" and ink.pick(right) == "skein", true)
	check(id + ".pick", ink.pick(DOT), wanted)


func _record(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		edges.append([event.pressed, event.double_click, event.position])


func _pair(tag: String, p: Vector2, initial: String, wanted: String) -> void:
	var id := "parent." + tag
	var ink = atlas.plot._ink
	var aim: Vector2 = atlas.plot.global_position + p
	var shared := p == DOT
	var camera := ["moons", "vela"] if tag == "alone" else ["system", "star"]
	var start := camera + [initial, initial, PIN, "Orbit"]
	var first := camera + ([initial, initial, BURN, "Orbit"] if shared else [wanted, wanted, PIN, "Target"])
	var old = atlas.prediction()
	move(aim)
	await _settle()
	check(id + ".start", _view() == start and _intact() and root.gui_get_hovered_control() == atlas.plot, true)
	if shared:
		_shared(id + ".before", wanted, tag == "reversed")
	elif tag == "name":
		check(id + ".badge", ink.pick(p, false), wanted)
	else:
		check(id + ".isolated", _under(p) == [wanted] and ink.pick(p, false) == null \
			and ink.pick(p) == wanted and atlas.plot._nearest(p) < 0.0, true)
	if tag == "dot":
		await capture("parent_overview")
	edges.clear()
	button(aim, MOUSE_BUTTON_LEFT, true)
	check(id + ".down", _view() == start and _intact() and atlas.plot._pressed == MOUSE_BUTTON_LEFT, true)
	button(aim, MOUSE_BUTTON_LEFT, false)
	check(id + ".first", _view(), first)
	await _settle()
	check(id + ".redraw", _intact() and _view() == first and (atlas.prediction() == old) == shared, true)
	if shared:
		_shared(id + ".pinned", wanted, tag == "reversed")
	else:
		check(id + ".redrawn_hit", ink.pick(p, tag != "name"), wanted)
	if tag == "dot":
		await capture("parent_pin")
	button(aim, MOUSE_BUTTON_LEFT, true, true)
	var focused := _view()
	check(id + ".focus", focused, ["target", wanted, wanted, wanted, first[4], first[5]])
	old = atlas.prediction()
	button(aim, MOUSE_BUTTON_LEFT, false)
	check(id + ".released", _view() == focused and atlas.plot._pressed == MOUSE_BUTTON_NONE and _intact(), true)
	await _settle()
	check(id + ".edges", edges, [[true, false, p], [false, false, p], [true, true, p], [false, false, p]])
	var globe := _body(atlas.focus_id)
	check(id + ".settled", _intact() and _view() == focused and atlas.prediction() == old \
		and globe.inside and globe.radius > 100.0, true)
	if tag == "dot":
		await capture("parent_focus")


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _prepare(select_orra := "", mode := "System") -> void:
	await click("Orbit")
	if atlas.cursor_s != PIN:
		await type_number("Time", "420.125")
	await click(mode)
	await _settle()
	if select_orra.is_empty():
		return
	var id := "parent." + select_orra
	var menu := picker.get_popup()
	var target := -1
	for i in picker.item_count:
		if picker.get_item_metadata(i) == "orra":
			target = i
	await click("Destination")
	check(id + ".open", target >= 0 and menu.visible, true)
	for i in menu.item_count + 1:
		var index := menu.get_focused_item()
		if index == target:
			break
		await _key(KEY_UP if index > target else KEY_DOWN)
	await _key(KEY_ENTER)
	await _settle()
	check(id + ".picker", not menu.visible and picker.get_selected_metadata() == "orra" and atlas.selects_body("orra"), true)


func _wheel(p: Vector2, steps: int) -> void:
	var wheel := MOUSE_BUTTON_WHEEL_DOWN if steps < 0 else MOUSE_BUTTON_WHEEL_UP
	for i in absi(steps):
		button(atlas.plot.global_position + p, wheel, true)
		button(atlas.plot.global_position + p, wheel, false)
	await _settle()


# The same coast sample is under Skein in Plane and under Vela after
# a short rotation. Selecting Vela hides Skein and can move Vela into
# the vacated row. Neither case should consume the first route motion.
func _retiring_name(rotated: bool) -> void:
	var tag := "parent.shift." if rotated else "parent.retire."
	var coast := Queue.new()
	var initial := coast.snapshot()
	atlas = Atlas.new()
	atlas.position = Vector2(0, 76)
	root.add_child(atlas)
	atlas.present(actor, [], CLOCK, coast, false)
	await process_frame
	await type_number("Span", "900000")
	await click("System")
	await click("ViewPlane")
	await _settle()
	var plot = atlas.plot
	if rotated:
		drag(plot.get_global_rect().get_center(), Vector2(6, 0), MOUSE_BUTTON_RIGHT)
		await _settle()
	var p := Vector2(481, 98)
	var camera := [plot._center, plot.basis, plot.scale_px]
	var name_box := _name_box("vela")
	var cover := "vela" if rotated else "skein"
	var click_at := (name_box.end - Vector2(5, 18)).round() if rotated else name_box.get_center().round()
	check(tag + "names", name_box.has_area() and atlas.selects_body("skein") and plot._ink._overview \
		and atlas.focus_id == "star" and _name_box("skein").has_area() and _name_box(cover).grow(-3).has_point(p) \
		and is_same(plot._ink.pick(p, false), cover) and name_box.has_point(click_at) \
		and (not rotated or plot._nearest(click_at) < 0.0), true)
	var draws := []
	plot._ink.draw.connect(func(): draws.append(true), CONNECT_ONE_SHOT)
	var aim: Vector2 = plot.global_position + click_at
	move(aim)
	button(aim, MOUSE_BUTTON_LEFT, true)
	button(aim, MOUSE_BUTTON_LEFT, false)
	check(tag + "target", atlas.selects_body("vela") and atlas.cursor_s == 0.0 and not atlas.pinned \
		and [plot._center, plot.basis, plot.scale_px] == camera and not plot._pressed, true)
	var eta: float = plot._nearest(p)
	var mid: Dictionary = atlas.coast.at(450000.0, "star")
	check(tag + "coast", atlas.rows.size() == 1 and atlas.rows[0].role == "coast" and mid \
		and plot.project(mid.position_m).distance_to(p) < 0.5 and eta > 0.0 \
		and not atlas.marks.any(func(m): return plot.project(m.position_m).distance_to(p) < 12.0), true)
	move(plot.global_position + p)
	check(tag + "immediate", draws.is_empty() and root.gui_get_hovered_control() == plot \
		and not atlas.pinned and atlas.cursor_s == eta, true)
	await _settle()
	check(tag + "clear", draws == [true] and not _name_box("skein").has_area() \
		and plot._ink.pick(p, false) == null and plot._nearest(p) == eta \
		and (not rotated or _name_box("vela").has_area() and _name_box("vela") != name_box), true)
	move(plot.global_position + p)
	check(tag + "replay", atlas.cursor_s == eta and not atlas.pinned and atlas.selects_body("vela") \
		and [plot._center, plot.basis, plot.scale_px] == camera and atlas.clock_s == CLOCK and not atlas.running \
		and [actor.snapshot(), schedule.snapshot()] == before and coast.snapshot() == initial, true)
	atlas.queue_free()
	await process_frame


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
	actor = vehicle(1750000.0, 0.0)
	actor.reference = Reference.new(CLOCK)
	var burn := {"epoch_s": BURN, "forward_mps": 12.0, "outward_mps": 0.0, "normal_mps": 0.0}
	check("parent.draft", schedule.command(actor, "add", burn) and not schedule.active(), true)
	before = [actor.snapshot(), schedule.snapshot()]
	atlas = Atlas.new()
	atlas.position = Vector2(0, 76)
	root.add_child(atlas)
	picker = atlas.console.get_node("Destination")
	atlas.plot.gui_input.connect(_record)
	atlas.plan_requested.connect(func(_t, _p): receipts.append("plan"))
	atlas.proposal_requested.connect(func(_o): receipts.append("review"))
	atlas.advance.connect(func(_t): receipts.append("advance"))
	atlas.play_requested.connect(func(_p): receipts.append("play"))
	atlas.back.connect(func(): receipts.append("back"))
	atlas.present(actor, [], CLOCK, schedule, false)
	await process_frame
	await type_number("Span", "6400.125")
	await _prepare()
	await _pair("selected", DOT, "skein", "skein")
	await _prepare()
	await _pair("orra", Vector2(581, 114), "skein", "orra")
	await _prepare()
	var badge := _name_box("vela")
	check("parent.name.visible", badge.has_area() and not _name_box("skein").has_area(), true)
	await _pair("name", badge.get_center().round(), "orra", "vela")
	await _prepare("reversed")
	drag(atlas.plot.get_global_rect().get_center(), Vector2(90, 0), MOUSE_BUTTON_RIGHT)
	await _settle()
	await _pair("reversed", DOT, "orra", "vela")
	await _prepare()
	var center: Vector2 = atlas.plot.size * 0.5
	await _wheel(center, -7)
	check("parent.star.unlabeled", atlas.plot._ink._distant and not _name_box("star").has_area(), true)
	await _pair("star", center, "vela", "star")
	await _prepare("alone", "Moons")
	var moon := _body("skein")
	check("parent.alone.visible", moon.inside and _name_box("skein").has_area() \
		and moon.at.distance_to(_body("vela").at) > 100.0, true)
	await _pair("alone", moon.at.round(), "orra", "skein")
	await _prepare("dot")
	await _wheel(DOT, 11)
	check("parent.dot.closer", not atlas.plot._ink._overview and _under(DOT) == ["skein", "vela"] \
		and atlas.plot._ink.pick(DOT) == "skein", true)
	await click("Fit")
	await _settle()
	await _pair("dot", DOT, "orra", "vela")
	check("parent.commands", receipts, [])
	atlas.queue_free()
	await process_frame
	await _retiring_name(false)
	await _retiring_name(true)
	print("DONE ", count)
	quit(1 if failed else 0)

extends SceneTree
## CREW-01. Viewport events pass through the same buttons as the player.
const PanelView = preload("res://client/crew/panel.gd")
const Roster = preload("res://core/crew/roster.gd")
const Context = preload("res://core/crew/context.gd")
const Fleet = preload("res://core/program/fleet.gd")
const Yard = preload("res://core/yard/yard.gd")

var roster := Roster.new()
var world := Fleet.new()
var screen: PanelView
var count := 0
var failed := 0
var desk_requested := false
var actions := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	if not ok:
		failed += 1
	count += 1
	print("CASE ", JSON.stringify({"id": "CREW-UI." + id, "ok": ok, "actual": actual, "expected": expected, "tolerance": 0.0}))


func _initialize() -> void:
	run.call_deferred()


func _submit(action: String, id: String, tag: String, item: String) -> void:
	var context := Context.build(world)
	var before := [roster.mass_kg("flight-1"), roster.mass_kg("flight-2")]
	var ok := roster.command(action, id, tag, context, item)
	actions.append([action, id, tag, item])
	if ok:
		for i in world.ships.size():
			var craft = world.ships[i]
			var data: Dictionary = craft.state.duplicate(true)
			var delta: float = roster.mass_kg(Context.ship_tag(world, i)) - before[i]
			data.design.payload_kg += delta
			data.mass_kg += delta
			if not craft.restore(data):
				check("payload_error", false, true)
	screen.present(roster, context, context.selected)
	screen.set_notice(roster.reason)


func reopen() -> void:
	if screen:
		screen.free()
	screen = PanelView.new()
	screen.command.connect(_submit)
	screen.desk.connect(func(): desk_requested = true)
	screen.present(roster, Context.build(world), "flight-1")
	root.add_child(screen)
	await process_frame


func click(id: String) -> void:
	var b: Button = screen.get_node(id)
	if not b.is_visible_in_tree() or b.disabled:
		check("unavailable." + id, false, true)
		return
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.pressed = down
		e.position = b.get_global_rect().get_center()
		e.button_index = MOUSE_BUTTON_LEFT
		root.push_input(e, true)
	await process_frame


func press(code: Key) -> void:
	for down in [true, false]:
		var k := InputEventKey.new()
		k.keycode = code
		k.pressed = down
		root.push_input(k, true)
	await process_frame


func capture(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("png." + tag, frame.save_png("res://reports/crew-" + tag + ".png"), OK)
	var portrait := 0
	var text := 0
	for x in range(365, 530, 2):
		for y in range(174, 345, 2):
			var c := frame.get_pixel(x, y)
			portrait += int(c.r > 0.40 and c.r > c.b * 1.15)
	for x in range(825, 1235, 2):
		for y in range(195, 660, 2):
			text += int(frame.get_pixel(x, y).get_luminance() > 0.58)
	check("profile." + tag, portrait > 180, true)
	check("controls." + tag, text > 220, true)


func run() -> void:
	world.add(Yard.default_design())
	world.add(Yard.default_design())
	world.selected = 0
	var a := "flight-1"
	var b := "flight-2"
	var launch_mass: float = world.ships[0].state.mass_kg
	await reopen()
	check("focus", screen.member, "nara")
	check("selected", screen.target, a)
	await capture("roster")
	await click("Take")
	check("issue", roster.state.gear.kit.holder, "nara")
	await click("Board")
	check("board", roster.location("nara"), a)
	check("mass", world.ships[0].state.mass_kg, launch_mass + 112)
	await click("Pilot")
	check("pilot", roster.pilot(a), "nara")
	await click("Next")
	check("dest", screen.target, b)
	await click("Transfer")
	check("reserve", roster.state.pending.nara.target, b)
	check("reserve_mass", world.ships[0].state.mass_kg, launch_mass + 112)
	var copy := Roster.new()
	check("restore", copy.restore(JSON.parse_string(JSON.stringify(roster.snapshot(), "", true, true)), Context.build(world)), true)
	roster = copy
	await reopen()
	check("resume_target", screen.target, b)
	await capture("transfer")
	await click("Hatch")
	check("closed", not roster.access(b, Context.build(world)), true)
	check("cancel", roster.state.pending.is_empty(), true)
	await click("Complete")
	check("warning", not screen.get_node("Notice").text.is_empty(), true)
	check("cancel_kept", roster.location("nara"), a)
	await click("Hatch")
	await click("Transfer")
	await click("Complete")
	check("finish", roster.location("nara"), b)
	check("finish_mass", world.ships[0].state.mass_kg, launch_mass)
	check("second_mass", world.ships[1].state.mass_kg, launch_mass + 112)
	await click("Eva")
	check("exterior", roster.location("nara"), "eva/nara")
	check("exterior_mass", world.ships[1].state.mass_kg, launch_mass)
	await click("Monitor")
	check("monitor", roster.state.monitor, true)
	await click("Distress")
	await click("Hatch")
	await click("Prev")
	check("call", roster.state.people.nara.distress, true)
	await capture("rescue")
	await click("Rescue")
	check("rescue", roster.location("nara"), a)
	check("rescue_mass", world.ships[0].state.mass_kg, launch_mass + 112)
	await click("Stow")
	check("stow", roster.state.gear.kit.bay, a)
	await click("Disembark")
	check("base", roster.location("nara"), "cairn")
	check("stowed_mass", world.ships[0].state.mass_kg, launch_mass + 12)
	await press(KEY_DOWN)
	check("cycle", screen.member, "elio")
	await press(KEY_B)
	await press(KEY_P)
	check("keyboard_pilot", roster.pilot(a), "elio")
	await click("Relieve")
	check("remote", roster.pilot(a), "")
	await click("Crew0")
	check("person", screen.member, "nara")
	await click("Gear1")
	await click("Take")
	check("case", roster.state.gear.case.holder, "nara")
	await click("LogPrev")
	check("page", screen.history_page > 0, true)
	await click("LogNext")
	check("latest", screen.history_page, 0)
	await capture("returned")
	var count_before := actions.size()
	screen.hide()
	await press(KEY_E)
	check("hidden", actions.size(), count_before)
	screen.show()
	await click("Desk")
	check("return", desk_requested, true)
	print("DONE ", count)
	quit(1 if failed else 0)

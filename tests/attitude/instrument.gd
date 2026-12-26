extends SceneTree
## Real workshop hardware and pointer events through the range adapter.
const DISPLAY := "res://client/flightline/attitude.gd"
const Controller = preload("res://core/attitude/controller.gd")
const Kit = preload("res://core/berthing/kit.gd")
const Craft = preload("res://core/rigid/craft.gd")
const F = Craft.F
var page
var count := 0
var failed := 0


class Deck extends Control:
	var session := {}
	var rate := 0.0
	var closed := false
	var page

	func busy() -> bool:
		return false

	func _input(event: InputEvent) -> void:
		if event is InputEventKey and page:
			page.keyboard(event)

	func play(value: bool) -> void:
		rate = 1.0 if value else 0.0
		page.sync_flight()

	func jump(seconds: float) -> void:
		var line = session.line
		var pilot: Controller = line.attitude()
		if pilot:
			var sample := Controller.tracker(line.a, line.b)
			assert(pilot.advance(line.a, seconds, Callable(), sample))
		else:
			assert(line.a.advance(seconds))
		assert(line.b.advance(seconds))
		page.sync_flight()


class TestLine:
	var a: Craft
	var b: Craft
	var pilot := Controller.new()
	var detached := false
	var calls := []
	var reason := ""
	var targets := []

	func active() -> Craft:
		return a

	func attitude() -> Controller:
		return null if detached else pilot

	func control_owner() -> String:
		if detached:
			return "detached"
		return "attitude" if pilot.active() else "manual"

	func attitude_targets() -> Array:
		return targets

	func steer(action: String, raw: Dictionary) -> bool:
		calls.append([action, raw.duplicate(true)])
		var ok := true
		match action:
			"engage":
				var args := raw.duplicate()
				args.erase("mode")
				ok = pilot.engage(a, raw.mode, args, b if raw.mode == "target" else null)
			"cancel": pilot.cancel(a)
			"damping": ok = pilot.manual(a, "damping", raw.value)
			_: return false
		reason = pilot.reason
		return ok


var deck := Deck.new()
var line := TestLine.new()


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed += int(not ok)
	count += 1
	print("CASE ", JSON.stringify({"id": "STEER_UI." + id, "ok": ok, "actual": actual, "expected": expected}))


func _initialize() -> void:
	call_deferred("_exercise")


func _exercise() -> void:
	var available := ResourceLoader.exists(DISPLAY)
	check("entry", available, true)
	if available:
		var setup := {"pitch_deg": 15.0, "yaw_deg": -18.0, "roll_deg": 25.0, "inclination_deg": 24.0}
		var pair := Kit.formation(Kit.blueprint(true).resolved(), Kit.blueprint(false).resolved(), 0, 0, setup)
		line.a = pair.a
		line.b = pair.b
		line.a.stage()
		line.targets = [{"id": 47, "name": line.b.state.name, "craft": line.b}]
		deck.session = {"line": line}
		root.add_child(deck)
		page = load(DISPLAY).new()
		page.position = Vector2(0, 76)
		page.size = Vector2(1280, 724)
		deck.page = page
		deck.add_child(page)
		page.connect_range(deck)
		page.advance.connect(deck.jump)
		page.play_requested.connect(deck.play)
		page.back.connect(func(): deck.closed = true)
		page.sync_flight()
		await process_frame
		check("view", page.has_method("present"), true)
		check("adapter", page.has_method("sync_flight"), true)
		await controls()
		await follow()
	print("DONE ", count)
	quit(1 if failed else 0)


func control(id: String) -> Control:
	return page.find_child(id, true, false)


func click(id: String) -> void:
	var position := control(id).get_global_rect().get_center()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = position
		root.push_input(event, true)


func key(code: Key, unicode := 0) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		event.unicode = unicode
		root.push_input(event, true)


func enter(id: String, value: String) -> void:
	var edit: LineEdit = control(id)
	edit.grab_focus()
	edit.select_all()
	for character in value:
		key(character.to_upper().unicode_at(0), character.unicode_at(0))
	key(KEY_ESCAPE)


func capture(tag: String) -> void:
	await process_frame
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image().get_region(Rect2i(page.get_global_rect()))
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("png." + tag, frame.save_png("res://reports/attitude_" + tag + ".png"), OK)
	var shade := {}
	var sky := 0
	var ground := 0
	for x in range(395, 786, 3):
		for y in range(136, 527, 3):
			var tint := frame.get_pixel(x, y)
			shade[tint.to_rgba32()] = true
			sky += int(tint.b - tint.r > 0.16)
			ground += int(tint.r - tint.b > 0.12)
	check("color." + tag, shade.size() > 750, true)
	check("orientation." + tag, sky > 300 and ground > 300, true)


func controls() -> void:
	var initial := line.a.snapshot()
	var receiver := line.b.snapshot()
	check("initial.manual", not line.pilot.active(), true)
	check("initial.preview", control("Draft").text, "PREVIEW")
	click("Prograde")
	check("preview.nominal", page.selected, "prograde")
	check("preview.angle", page.reading.pointing_deg > 10.0, true)
	check("sphere.right", page.sphere.project(Vector3.RIGHT).point, Vector2(486, 263))
	check("sphere.top", page.sphere.project(Vector3.BACK).point, Vector2(286, 63))
	check("sphere.nose", page.sphere.project(Vector3.UP).point, Vector2(286, 263))
	check("sphere.horizon", page.sphere.cues.velocity.behind, false)
	check("sphere.match", page.sphere.cues.velocity.point.distance_to(page.sphere.cues.aim.point) < 0.001, true)
	await capture("bearing")
	click("Retrograde")
	check("sphere.hidden", page.sphere.cues.aim.behind, true)
	await capture("reverse")
	for id in ["Radial", "Inward", "Normal", "Antinormal", "Target", "Hold"]:
		click(id)
		check("preview." + id, page.selected, id.to_lower())
	check("preview.private", initial == line.a.snapshot() and receiver == line.b.snapshot(), true)
	check("preview.calls", line.calls.size(), 0)
	click("RollLock")
	check("options.free", control("RollOffset").editable, false)
	click("RollLock")
	enter("RollOffset", "bad")
	click("Engage")
	check("options.bad", line.calls.size(), 0)
	enter("RollOffset", "24.5")
	click("Jets")
	click("Prograde")
	click("Engage")
	check("engage.intent", line.calls.back()[0], "engage")
	check("engage.target.ignored", line.calls.back()[1].has("target_id"), false)
	check("engage.mode", line.pilot.mode, "prograde")
	check("engage.jets", line.pilot.snapshot().jets, true)
	check("engage.roll", line.pilot.snapshot().roll_deg, 24.5)
	check("engage.frozen", initial == line.a.snapshot(), true)
	check("engage.live", control("Draft").text, "ACTIVE")
	click("Play")
	check("clock.play", deck.rate, 1.0)
	key(KEY_SPACE)
	check("clock.pause", deck.rate, 0.0)
	enter("Interval", "-2")
	click("Advance")
	check("clock.reject", line.a.state.tick, 0)
	enter("Interval", "0.375")
	click("Advance")
	check("clock.tick", line.a.state.tick, 45)
	check("clock.moving", F.norm(line.a.state.angular_rps) > 0.0, true)
	check("clock.slip", F.norm(page.reading.error_dps) > 0.0, true)
	check("clock.meter", page.reading.used_kg > 0.0, true)
	var r: Dictionary = page.reading
	var top: float = r.bias_nm[2] + r.positive_nm[2]
	check("clock.yaw.memory", r.bias_nm[2] > 0.0, true)
	check("clock.yaw.display", control("YawMax").text, "%+.2f" % top)
	check("clock.yaw.envelope", top >= r.command_nm[2] - 1e-5, true)
	await capture("steering")
	check("clock.committed", control("Draft").text, "ACTIVE")
	check("clock.live_sample", page.reading == line.pilot.view(line.a), true)


func follow() -> void:
	click("Target")
	check("target.review", line.pilot.mode, "prograde")
	check("target.index", page.target_id, 47)
	click("Engage")
	check("target.applied", line.pilot.target_id, 47)
	var more := Craft.new()
	more.restore(line.b.snapshot())
	line.targets.push_front({"id": 11, "name": line.b.state.name, "craft": more})
	page.sync_flight()
	check("target.order", control("Companion").selected, 1)
	check("target.identity", page.target_id, 47)
	enter("Interval", "0.05")
	click("Advance")
	check("target.active", line.pilot.mode, "target")
	check("target.motion", line.a.state.tick, 51)
	await capture("target")
	var stable := line.pilot.snapshot()
	var current := line.pilot
	line.pilot = Controller.new()
	click("Cancel")
	check("owner.stale", current.snapshot() == stable, true)
	check("owner.warning", control("Hint").text.contains("active body changed"), true)
	line.pilot = current
	page.sync_flight()
	var before := line.a.snapshot()
	enter("Damping", "140")
	click("Damp")
	check("damping.reject", before == line.a.snapshot() and line.pilot.active(), true)
	enter("Damping", "35")
	click("Damp")
	check("damping.manual", line.pilot.active(), false)
	check("damping.set", line.a.state.controls.damping, 0.35)
	check("damping.neutral", line.a.state.controls.pitch, 0.0)
	click("Hold")
	click("Engage")
	check("hold.live", line.pilot.mode, "hold")
	click("Cancel")
	check("hold.manual", line.pilot.active(), false)
	line.targets.clear()
	page.sync_flight()
	click("Target")
	click("Engage")
	check("target.missing", line.pilot.active(), false)
	check("target.missing.warning", control("Hint").text.contains("another flight"), true)
	line.detached = true
	page.sync_flight()
	check("detached.read", control("Engage").disabled and control("Damp").disabled, true)
	check("detached.hint", control("Hint").text.contains("separated"), true)
	control("Interval").grab_focus()
	key(KEY_T)
	check("return.focus", deck.closed, false)
	key(KEY_ESCAPE)
	key(KEY_T)
	check("return", deck.closed, true)

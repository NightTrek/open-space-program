extends SceneTree

const Orbit = preload("res://core/orbit.gd")
const Mission = preload("res://core/mission.gd")
const Checkpoint = preload("res://client/checkpoint.gd")
var failures := 0
var count := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = absf(actual - expected) <= tolerance if tolerance > 0 else actual == expected
	if not ok:
		failures += 1
	count += 1
	print("CASE ", JSON.stringify({"id": id, "ok": ok, "expected": expected,
		"actual": actual, "tolerance": tolerance}))


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	match args[0]:
		"unit":
			unit()
		"depart", "arrive", "receipt", "corrupt":
			await journey(args[0])
		_:
			quit(2)
			return
	print("DONE ", count)
	quit(1 if failures else 0)


func unit() -> void:
	var m = Mission.new()
	check("ORB-01.depart", m.plan.departure, 252.116575093, 1e-8)
	check("ORB-01.arrive", m.plan.arrival, 234.577441323, 1e-8)
	check("ORB-01.time", m.plan.seconds, 1951.520842387, 1e-8)
	check("ORB-01.lead", rad_to_deg(m.plan.lead), 32.672240396, 1e-8)
	check("ORB-02.zero", Orbit.transfer(1, 0, 3), {})
	check("ORB-02.reverse", Orbit.transfer(1, 2, 1), {})
	check("ORB-02.nan", Orbit.transfer(NAN, 1, 2), {})
	for i in range(1, 101):
		var r := i * 120000.0
		var outer := r * (1.0 + i / 20.0)
		var p := Orbit.transfer(Mission.MU, r, outer)
		var h1: float = r * (sqrt(Mission.MU / r) + p.departure)
		var h2: float = outer * (sqrt(Mission.MU / outer) - p.arrival)
		check("ORB-03.momentum.%d" % i, h1 / h2, 1.0, 1e-12)
	for i in 7:
		var before: Dictionary = m.snapshot()
		for action in Mission.STEPS + ["complete", "unknown"]:
			if action == m.next_action() and i < 6:
				continue
			check("CMD-01.%d.%s" % [i, action], m.apply(action), "wrong_phase")
		check("CMD-02.history.%d" % i, m.snapshot(), before)
		check("INV-01.stock.%d" % i, m.depot + m.aboard + m.port, 200)
		check("INV-02.money.%d" % i, m.carrier + m.buyer, 600)
		var copy = Mission.restore(JSON.parse_string(JSON.stringify(before)))
		check("SAVE-01.replay.%d" % i, state(copy), state(m))
		if i < 6:
			check("CMD-03.%d" % i, m.apply(Mission.STEPS[i]), "ok")
	check("INV-03.fuel", m.fuel, 46.03684874148, 1e-8)
	var low = Mission.new()
	low.apply("load")
	low.fuel = 100.0
	var old := state(low)
	check("CMD-04.reserve", low.apply("depart"), "reserve_low")
	check("CMD-04.unchanged", state(low), old)
	var invalid := [null, {}, 2, {"scenario": "v9", "actions": []},
		{"scenario": Mission.VERSION, "actions": ["deliver"]},
		{"scenario": Mission.VERSION, "actions": [1]},
		{"scenario": Mission.VERSION, "actions": [], "cash": 600},
		{"scenario": Mission.VERSION, "actions": Mission.STEPS + ["deliver"]}]
	for i in invalid.size():
		check("SAVE-02.reject.%d" % i, Mission.restore(invalid[i]) == null, true)
	var times := []
	for batch in 31:
		var start := Time.get_ticks_usec()
		for i in 1000:
			Orbit.transfer(Mission.MU, Mission.INNER + i, Mission.OUTER)
		times.append(Time.get_ticks_usec() - start)
	times.sort()
	print("BENCH ", JSON.stringify({"unit":"us/1000 transfers", "median":times[15], "p95":times[29]}))


func state(m) -> Array:
	return [m.depot, m.aboard, m.port, m.fuel, m.elapsed, m.buyer, m.carrier, m.journal.duplicate()]


func click(node: Button) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = node.get_global_rect().get_center()
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func journey(phase: String) -> void:
	var view = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(view)
	await process_frame
	var save: Button = view.get_node("Save")
	var restore_button: Button = view.get_node("Restore")
	var button: Button = view.get_node("Advance")
	var file := "user://test-freight.json"
	view.slot = file
	check("UI.boot", button.text, "Load filters")
	match phase:
		"depart":
			await click(restore_button)
			check("UI.missing", view.notice, "No valid save • Flight unchanged")
			await click(button)
			check("UI.load", view.mission.aboard, 200)
			await click(button)
			check("UI.depart", button.text, "Coast to rendezvous")
			await click(save)
			check("UI.saved", view.notice, "Checkpoint saved")
		"arrive":
			await click(restore_button)
			check("UI.relaunch", button.text, "Coast to rendezvous")
			await click(button)
			check("UI.elapsed", view.mission.elapsed, 1951.520842387, 1e-8)
			await click(button)
			check("UI.fuel", view.mission.fuel, 46.03684874148, 1e-8)
			await click(button)
			check("UI.dock", button.text, "Hand over filters")
			check("UI.no_early_payment", view.mission.carrier, 0)
			await click(button)
			check("UI.delivery", view.mission.port, 200)
			check("UI.payment", view.mission.carrier, 600)
			await click(save)
			check("UI.overwrite", view.notice, "Checkpoint saved")
		"receipt":
			await click(restore_button)
			check("UI.receipt", button.text, "Fly again")
			check("UI.receipt_amount", view.mission.carrier, 600)
			await click(button)
			check("UI.reset", state(view.mission), state(Mission.new()))
		"corrupt":
			await click(button)
			var before := state(view.mission)
			for payload in ["{", "x".repeat(4097), '{"scenario":"first-freight/1","actions":["dock"]}']:
				var stream := FileAccess.open(file, FileAccess.WRITE)
				stream.store_string(payload)
				stream.close()
				await click(restore_button)
				check("UI.rejected.%d" % payload.length(), view.notice, "No valid save • Flight unchanged")
				check("UI.intact.%d" % payload.length(), state(view.mission), before)

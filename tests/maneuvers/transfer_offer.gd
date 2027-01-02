extends "res://tests/maneuvers/duration_guard.gd"
## Delete updates a LineEdit before its change signal. Check the visible
## inputs both when the forecast arrives and when the pilot adopts it.
const NOW := 12.03125
const FIT := 195.5 - NOW
const EPOCHS := [75.5, 195.5]
const FITTED := [EPOCHS, false, FIT, FIT, "183.46875", EPOCHS, EPOCHS, true]
const CONSOLE := "Range/Atlas/Console/"
const WORKER_TIMEOUT_MS := 30000
var changes := []
var source
var peer
var queue
var other
var other_schedule := {}
var states := PackedByteArray()


class FrameProbe extends Node:
	signal visit

	func _process(_delta: float) -> void:
		visit.emit()


func _remember_pair() -> void:
	source = line.active()
	peer = line.flights[1 - line.selected].bodies[0]
	queue = line.burns()
	other = line.flights[1 - line.selected].burns
	other_schedule = other.snapshot()
	states = var_to_bytes([source.state, peer.state])


func _paused_pair() -> bool:
	return app.session.line == line and line.active() == source and planner.ship == source and planner.target == peer \
		and queue == line.burns() and queue == planner.queue and not queue.active() \
		and other == line.flights[1 - line.selected].burns and other.snapshot() == other_schedule \
		and var_to_bytes([source.state, peer.state]) == states and line.clock_s == NOW and planner.reading.now_s == NOW \
		and line.control_owner() == "manual" and not deck.busy() and deck.rate == 0.0 and not planner.running


func _prepare(tag: String, depart := "75.5", duration := "120") -> void:
	orders = []
	changes = []
	submissions = []
	await _open_workshop()
	await _pair(tag, NOW)
	_remember_pair()
	await _desk("Target")
	var ui = planner.ui
	await _replace(tag + ".span", ui.fields.Horizon, "2")
	await _replace(tag + ".depart", ui.fields.Depart, depart)
	await _replace(tag + ".flight", ui.fields.Duration, duration)
	check(tag + ".ready", ui.current == "Target" and ui.buttons.Solve.is_visible_in_tree() and not ui.buttons.Solve.disabled
		and ui.number("Depart") == 75.5 and ui.number("Duration") == 120.0 and planner.span_s == 2.0
		and not planner.busy() and not planner.solution and schedule.nodes.is_empty() and schedule.previous.is_empty()
		and _unchanged() and _paused_pair(), true)


func _display(rehearsal := false) -> Array:
	var ui = planner.ui
	var epoch := func(n): return n.epoch_s
	# Rehearsed markers use simulated firing times. Match their offer IDs
	# while checking the requested epochs on the proposal and ruler.
	var marker := func(n): return n.get("id", "") if rehearsal else n.epoch_s
	var view := [planner.solution.get("nodes", []).map(epoch), ui.buttons.UsePair.disabled, planner.span_s,
		ui.number("Horizon"), ui.fields.Horizon.text, ui.ruler._ticks().map(epoch),
		planner.trace.get("nodes", []).map(marker), is_same(planner.trace, planner.plot.result)]
	if rehearsal:
		view.append_array([planner.physical, planner.trace.has("impulse_ns")])
	return view


func _solve(tag: String) -> bool:
	_tap(_path("Solve"))
	check(tag + ".started", planner.working() and _unchanged(), true)
	var deadline := Time.get_ticks_msec() + WORKER_TIMEOUT_MS
	while planner.busy() and Time.get_ticks_msec() < deadline:
		await process_frame
	var ready: bool = not planner.busy() and planner.solution.get("ok", false) and _unchanged() and _paused_pair()
	check(tag + ".fitted", [ready, _display()], [true, FITTED])
	return ready


func _aim(button: Button) -> bool:
	var motion := InputEventMouseMotion.new()
	motion.position = button.get_global_rect().get_center()
	motion.global_position = motion.position
	root.push_input(motion, true)
	return button.is_visible_in_tree() and root.gui_get_hovered_control() == button


func _delete_last(tag: String, id: String) -> void:
	var ui = planner.ui
	var field: LineEdit = ui.fields[id]
	var original := field.text
	var focused := await _focus_field(field, false)
	_duration_key(KEY_END)
	_duration_key(KEY_LEFT, "", true)
	check(tag + ".selection", [focused, field.get_selected_text(), _aim(ui.buttons.UsePair)],
		[true, original.right(1), true])
	field.text_changed.connect(changes.append)
	field.text_submitted.connect(submissions.append)
	_duration_key(KEY_DELETE)
	var edited := original.left(-1)
	check(tag + ".delete", [field.text, ui.number(id), field.has_focus(), field.is_editing(), changes, _unchanged()],
		[edited, edited.to_float(), true, true, [], true])


# A real replacement consumes fresh IDs and pushes one undo entry. A
# rejected click cannot even spend the IDs, including before the next frame.
func _use(tag: String, nodes: Array, accept: bool) -> void:
	var ui = planner.ui
	var button: Button = ui.buttons.UsePair
	var edges := []
	button.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			edges.append(event.pressed))
	var expected := schedule.duplicate(true)
	var sent := []
	if accept:
		sent.append(["replace", {"nodes": nodes}])
		expected.previous.append(schedule.nodes)
		expected.status = "Draft"
		for row in nodes:
			var node: Dictionary = row.duplicate()
			node.id = "node-" + str(expected.next)
			expected.next += 1
			expected.nodes.append(node)
	var frame := Engine.get_process_frames()
	if ui.current == "Target" and button.text == "Use both burns" and _aim(button):
		_tap(_path("UsePair"))
	check(tag + ".click", [edges, Engine.get_process_frames() - frame], [[true, false], 0])
	check(tag + ".dispatch", orders, sent)
	check(tag + ".immediate", queue.snapshot() == expected and _paused_pair() and (accept or _unchanged()), true)
	await _wait()
	check(tag + ".settled", orders == sent and queue.snapshot() == expected and planner.reading.nodes == expected.nodes
		and not planner.solution and not planner.busy() and _paused_pair(), true)
	if not accept:
		check(tag + ".untouched", ui.current == "Target" and button.disabled and _unchanged(), true)
		return
	var undo: Button = ui.buttons.Undo
	var available: bool = ui.current == "Burn" and not undo.disabled and _aim(undo)
	if available:
		_tap(_path("Undo"))
	await _wait()
	var undone := schedule.duplicate(true)
	undone.next += nodes.size()
	check(tag + ".undo", available and orders == sent + [["undo", {}]] and queue.snapshot() == undone
		and planner.reading.nodes == schedule.nodes and not planner.busy() and _paused_pair(), true)


func _adoption(tag: String, id: String, original: String, same: bool, action: String) -> void:
	var delayed := action == "wait"
	await _prepare(tag, original if id == "Depart" else "75.5", original if id == "Duration" else "120")
	if not await _solve(tag):
		return
	var nodes: Array = planner.solution.nodes.duplicate(true)
	var fit: Dictionary = planner.trace
	var frame := Engine.get_process_frames()
	await _delete_last(tag, id)
	var edited := original.left(-1)
	if delayed:
		await process_frame
	check(tag + ".timing", [Engine.get_process_frames() - frame, changes, planner.ui.fields[id].text],
		[1 if delayed else 0, [edited] if delayed else [], edited])
	if delayed:
		check(tag + ".withdrawn", not planner.solution and planner.ui.buttons.UsePair.disabled, true)
	elif action == "retry":
		# A second Solve must not associate the old offer with the new times.
		# Stop it before the desk can collect the new result.
		_tap(_path("Solve"))
		check(tag + ".retry", planner.working() and not planner.solution and planner.ui.buttons.UsePair.disabled, true)
		if planner.working():
			_tap(_path("Solve"))
		check(tag + ".stopped", not planner.working() and Engine.get_process_frames() == frame and changes.is_empty(), true)
	await _use(tag, nodes, same)
	check(tag + ".notice", [changes, submissions, planner.ui.fields[id].text], [[edited], [], edited])
	check(tag + ".plot", planner.span_s == FIT and planner.ui.number("Horizon") == FIT
		and not is_same(fit, planner.trace) and is_same(planner.trace, planner.plot.result), true)


func _probe(offset: int) -> FrameProbe:
	var probe := FrameProbe.new()
	probe.process_priority = planner.process_priority + offset
	root.add_child(probe)
	return probe


func _publication(tag: String, same: bool, rehearsal := false) -> void:
	var edited := "120.0" if same else "12"
	await _prepare(tag, "75.5", edited + "0")
	if rehearsal and not await _solve(tag):
		return
	var original: Dictionary = planner.solution
	var estimate: Dictionary = planner.trace
	var action := "Preview" if rehearsal else "Solve"
	var before := _probe(-1)
	var after := _probe(1)
	await before.visit
	var frame := Engine.get_process_frames()
	_tap(_path(action))
	var job = planner._workers.front() if planner._workers.size() == 1 else null
	await _delete_last(tag, "Duration")
	# The worker runs on copies. Wait only for its completion, without
	# pumping deferred edits or consuming the result meant for the desk.
	var deadline := Time.get_ticks_msec() + WORKER_TIMEOUT_MS
	while job and job.thread.is_alive() and Time.get_ticks_msec() < deadline:
		OS.delay_msec(1)
	var complete: bool = job and job.kind == action.to_lower() and not job.thread.is_alive() and not job.cancelled()
	var pending: bool = not planner.solution and planner.span_s == 2.0 and planner.ui.buttons.UsePair.disabled
	if rehearsal:
		pending = is_same(original, planner.solution) and is_same(estimate, planner.trace) \
			and not planner.physical and _display() == FITTED
	check(tag + ".complete", complete and planner.working() and changes.is_empty() and pending and _unchanged(), true)
	await after.visit
	before.queue_free()
	after.queue_free()
	if not complete:
		return
	check(tag + ".order", [Engine.get_process_frames() - frame, planner._workers.size(), changes], [0, 0, []])
	var expected := FITTED if same else [[], true, 2.0, 2.0, "2", [], [], true]
	if rehearsal:
		var epochs := EPOCHS if same else []
		var markers := ["offer-0", "offer-1"] if same else []
		expected = [epochs, not same, FIT, FIT, "183.46875", epochs, markers, true, same, same]
	check(tag + ".publication", _display(rehearsal), expected)
	var offer: Dictionary = planner.solution
	var result: Dictionary = planner.trace
	if rehearsal:
		check(tag + ".recalculated", not is_same(estimate, result) and result.get("ok", false)
			and (is_same(original, offer) if same else not offer) and _unchanged() and _paused_pair(), true)
	await _wait()
	check(tag + ".notice", [changes, submissions, planner.ui.fields.Duration.text], [[edited], [], edited])
	check(tag + ".settled", _display(rehearsal), expected)
	check(tag + ".passive", _unchanged() and _paused_pair() and (not same or is_same(offer, planner.solution)), true)
	if rehearsal:
		check(tag + ".retained", is_same(result, planner.trace) and (same or not planner.solution)
			and not planner.busy() and planner._workers.is_empty(), true)


# Reuse the same planner on the other flight. A map review owns its
# proposal even when the now-hidden companion fields differ from the solve.
func _atlas_review() -> void:
	var tag := "offer.atlas"
	await _prepare(tag)
	if not await _solve(tag):
		return
	var first = queue
	var initial := schedule
	var receiver = peer
	await _desk("Return")
	await click("Range/Flights")
	await click("Range/Report/Focus1")
	check(tag + ".switch", line.active() == receiver and line.selected == 1 and line.burns() != first
		and first.snapshot() == initial and orders.is_empty(), true)
	_remember_pair()
	schedule = queue.snapshot()
	frozen = _stamp()
	if not deck.chart.visible:
		await click("Range/Map")
	await click("Range/Chart/System")
	var atlas = deck.get_node("Atlas")
	await click(CONSOLE + "Transfer")
	await click(CONSOLE + "Find")
	var proposal: Dictionary = atlas.solution.duplicate(true)
	var found: bool = proposal.get("ok", false) and proposal.get("destination") == "skein" and proposal.nodes.size() == 2
	check(tag + ".window", found, true)
	if not found:
		return
	await click(CONSOLE + "Review")
	await _wait()
	var ui = planner.ui
	check(tag + ".review", deck.pages.current == planner and not atlas.visible and planner.solution == proposal
		and ui.labels.destination.is_visible_in_tree() and not ui.buttons.UsePair.disabled and _unchanged() and _paused_pair(), true)
	check(tag + ".hidden", not ui.fields.Depart.is_visible_in_tree() and not ui.fields.Duration.is_visible_in_tree()
		and ui.number("Depart") != 75.5 and ui.number("Duration") != 120.0, true)
	await _use(tag, proposal.nodes, true)
	check(tag + ".original", first.snapshot() == initial and line.active() == receiver and _paused_pair(), true)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
	var args := OS.get_cmdline_user_args()
	var rehearsal := args.has("transfer_offer_rehearse")
	if args.has("transfer_offer_publish") or rehearsal:
		var prefix := "offer.rehearse." if rehearsal else "offer.publish."
		for same in [false, true]:
			await _publication(prefix + ("same" if same else "changed"), same, rehearsal)
			app.queue_free()
			await process_frame
	elif args.has("transfer_offer_atlas"):
		await _atlas_review()
	else:
		for row in [["flight", "Duration", "120", false, "use"], ["depart", "Depart", "75.5", false, "use"],
				["same_time", "Duration", "120.00", true, "use"], ["same_depart", "Depart", "75.50", true, "use"],
				["delayed", "Duration", "120", false, "wait"], ["solve", "Duration", "120", false, "retry"]]:
			await _adoption("offer." + row[0], row[1], row[2], row[3], row[4])
			app.queue_free()
			await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)

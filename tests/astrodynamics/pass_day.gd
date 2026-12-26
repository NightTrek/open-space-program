extends "res://tests/atlas_day.gd"
## Follow physical spacecraft through the ordinary navigation controls.
## Only the explicit Advance to pin operation changes the range clock.
const Wire = preload("res://core/storage/wire.gd")
const RECEIPT := "user://pass-analysis-day.receipt"
const VIEW := "Range/Atlas/Passes/"
var report_view


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "PASSES." + id, "ok": ok, "actual": actual, "expected": expected}))


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://pass-analysis-day.json"
	root.add_child(app)
	await process_frame
	var phase := OS.get_cmdline_user_args()
	if phase.has("pass_transfer"):
		await _crossing()
	elif phase.has("pass_peer"):
		await _two_launches()
	elif phase.has("pass_restore"):
		await _compare()
	else:
		await _primary()
	print("DONE ", count)
	quit(1 if failed else 0)


func _save_state(tag: String) -> void:
	await click("Nav/Save")
	check(tag + ".file", FileAccess.file_exists(app.slot + ".workshop"), true)
	var file := FileAccess.open(RECEIPT, FileAccess.WRITE)
	file.store_string(JSON.stringify(Wire.encode(app.session.snapshot())))
	file.close()


func _resume(tag: String) -> bool:
	if not await _restore(tag):
		return false
	var original: Variant = Wire.decode(JSON.parse_string(FileAccess.get_file_as_string(RECEIPT)))
	check(tag + ".identical", app.session.snapshot() == original, true)
	return not failed


func _pick(value: Variant, tag: String) -> bool:
	var destination: OptionButton = app.get_node(PANEL + "Destination")
	await click(PANEL + "Destination")
	var menu := destination.get_popup()
	check(tag + ".open", menu.visible, true)
	if not menu.visible:
		return false
	for i in menu.item_count:
		var focused := menu.get_focused_item()
		if focused >= 0 and is_same(destination.get_item_metadata(focused), value):
			break
		await press(KEY_DOWN)
	await press(KEY_ENTER)
	check(tag + ".closed", not menu.visible, true)
	check(tag + ".choice", is_same(destination.get_item_metadata(destination.selected), value), true)
	return not failed


func _report(tag: String) -> bool:
	await click(PANEL + "Target")
	check(tag + ".available", not app.get_node(PANEL + "Passes").disabled, true)
	if failed:
		return false
	await click(PANEL + "Passes")
	report_view = deck.get_node_or_null("Atlas/Passes")
	check(tag + ".visible", report_view != null and report_view.is_visible_in_tree(), true)
	if failed:
		return false
	while report_view.working():
		await process_frame
	check(tag + ".valid", report_view.result.get("ok", false), true)
	if failed:
		print(report_view.get_node("Notice").text)
	return not failed


func _primary() -> void:
	var neighbor := FileAccess.open(app.slot, FileAccess.WRITE)
	neighbor.store_string(NEIGHBOR)
	neighbor.close()
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	_tap("Range/Power/Guide")
	_tap("Range/Time/Speed0")
	await _advance("420")
	check("ascent", line.computer().status, "Orbit established")
	check("origin", line.active().state.name, "Spire")
	check("clock", line.clock_s, 420.0)
	if not await _chart("orbit") or not await _pick("vela", "orbit"):
		return
	var initial := line.snapshot()
	await text_in(PANEL + "Span", "9100")
	await press(KEY_ENTER)
	if not await _report("orbit"):
		return
	var result: Dictionary = report_view.result
	check("orbit.identified", result.primary_key, line.primary_key())
	check("orbit.body", result.target_key, line.primary_key())
	check("orbit.span", result.last_s, 9100.0)
	var passes: Array = result.events.filter(func(row): return row.verified_pass)
	check("orbit.all", passes.size() >= 3, true)
	if not passes:
		return
	var pe: float = line.active().state.periapsis_m
	var radius: float = line.active().state.environment.radius_m
	check("orbit.periapsis", absf(passes[0].distance_m - radius - pe) < 1e-5, true)
	check("orbit.period", absf(passes[1].time_s - passes[0].time_s - line.active().state.period_s) < 1e-5, true)
	await click(VIEW + "Closest")
	check("orbit.near", report_view.selection.verified_pass, true)
	check("orbit.altitude", report_view.get_node("Altitude").text, "Altitude   " + String.num(pe / 1000.0, 6) + " km")
	await inspect("passes_orbit")
	var when: float = report_view.selection.time_s
	await click(VIEW + "Pin")
	check("orbit.pin", atlas.pinned and atlas.cursor_s == when, true)
	check("orbit.no_command", line.snapshot() == initial, true)
	await click(PANEL + "Advance")
	await _wait()
	check("orbit.moved", absf(line.clock_s - 420.0 - when) < 1e-8, true)
	check("orbit.observed", absf(line.active().state.altitude_m - pe) < 0.001, true)
	print("PASS guided coast ", when, " s to ", line.active().state.altitude_m, " m, predicted ", pe)
	await press(KEY_M)
	await _save_state("orbit")


func _crossing() -> void:
	if not await _resume("transfer") or not await _chart("transfer"):
		return
	var initial := line.snapshot()
	await click(PANEL + "Transfer")
	await click(PANEL + "Find")
	check("transfer.window", atlas.solution.get("ok", false), true)
	if not atlas.solution:
		print(atlas.warning)
		return
	await click(PANEL + "Refine")
	while atlas.working():
		await process_frame
	check("transfer.measured", atlas.solution.get("finite", false), true)
	if not await _report("transfer"):
		return
	var result: Dictionary = report_view.result
	var boundaries := []
	for event in result.events:
		for item in event.boundaries:
			boundaries.append(item.kind)
	check("transfer.receiver", result.target_key.body_id, "skein")
	check("transfer.events", boundaries, ["ignition", "cutoff", "transition", "ignition", "cutoff"])
	check("transfer.through", result.points.back().source_key.body_id, "skein")
	check("transfer.near", result.closest.distance_m < 425000.0, true)
	print("PASS finite route ", boundaries, ", ", result.events.size(), " readings, closest ", result.closest.distance_m)
	var radius: float = System.environment("skein").radius_m
	var height: float = result.closest.distance_m - radius
	check("transfer.altitude", report_view.get_node("Altitude").text, "Altitude   " + String.num(height / 1000.0, 6) + " km")
	await inspect("passes_transfer")
	while not report_view.get_node("Previous").disabled:
		await click(VIEW + "Previous")
	await click(VIEW + "Row0")
	var row: Dictionary = report_view.selection
	check("transfer.departure_frame", row.source_key.body_id, "vela")
	check("transfer.destination_radius", report_view.get_node("Altitude").text,
		"Altitude   " + String.num((row.distance_m - radius) / 1000.0, 6) + " km")
	await click(VIEW + "Back")
	check("transfer.no_command", line.snapshot() == initial, true)
	check("transfer.preserved", atlas.solution.get("finite", false), true)
	await press(KEY_M)
	await _save_state("transfer")


func _two_launches() -> void:
	if not await _resume("second"):
		return
	check("second.unarmed", not line.burns().active() and line.burns().view(line.active()).nodes.is_empty(), true)
	var start := line.clock_s
	await click("Nav/Workshop")
	await click("Workshop/Site")
	await click("Workshop/Overlay/Site1")
	check("second.site", app.session.launch_site().key.body_id, "skein")
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	check("second.later", line.current().epoch_s, start)
	check("second.real", line.primary_id(), "skein")
	await click("Range/Power/Stage")
	await text_in("Range/Power/Target", "120")
	_tap("Range/Power/Guide")
	_tap("Range/Time/Speed0")
	await _advance("2000.003125")
	check("second.orbit", line.computer().status, "Orbit established")
	check("second.two", line.flights.size(), 2)
	check("second.younger", line.active().state.elapsed_s < line.flights.front().bodies[0].state.elapsed_s, true)
	await _save_state("second")


func _compare() -> void:
	if not await _resume("pair") or not await _chart("pair") or not await _pick(0, "pair"):
		return
	var initial := line.snapshot()
	await text_in(PANEL + "Span", "14000")
	await press(KEY_ENTER)
	if not await _report("pair"):
		return
	var result: Dictionary = report_view.result
	check("pair.peer", result.target_kind, "vessel")
	check("pair.no_radius", report_view.get_node("Altitude").visible, false)
	check("pair.source", result.primary_key.body_id, "skein")
	check("pair.target", result.target_key.body_id, "vela")
	check("pair.real_ids", report_view.get_node("Title").text.contains("#1") and report_view.get_node("Title").text.contains("#2"), true)
	check("pair.multiple", result.events.filter(func(row): return row.verified_pass).size() > 2, true)
	check("pair.peaks", result.events.filter(func(event): return event.tag == "peak").size(), 4)
	check("pair.enclosure", result.unresolved.size(), 0)
	await click(VIEW + "Farthest")
	check("pair.peak", result.farthest == report_view.selection, true)
	await click(VIEW + "Closest")
	var row: Dictionary = report_view.selection
	check("pair.closest", row.verified_pass and row.distance_m < 5400000.0, true)
	await inspect("passes_pair")
	await click(VIEW + "Pin")
	check("pair.pin", atlas.pinned and atlas.cursor_s == row.time_s, true)
	check("pair.read_only", initial == line.snapshot(), true)
	await click(PANEL + "Advance")
	await _wait()
	var focus := line.navigation_frame(result.target_key)
	var peer: Dictionary = line.flights.front().navigation_frame(0, preload("res://core/astrodynamics/navigation_frames.gd").vela(), {})
	# The two clocks advance on their respective tick grids. Bound
	# the separation estimate by distance traveled within each pending tick.
	var flight: Array = focus.position_m
	var target: Array = peer.position_m
	var measured := System.F.norm(System.F.add(target, flight, -1.0))
	var delay: float = focus.pending_s * System.F.norm(focus.velocity_mps) + peer.pending_s * System.F.norm(peer.velocity_mps)
	print("PASS pair ", row.time_s, " s, ", row.distance_m, " m vs ", measured, " m at individual ticks, motion allowance ", delay, " m")
	check("pair.advance", absf(measured - row.distance_m) < delay + 0.001, true)
	# Carry each of the two independently sampled positions to one date.
	# At these parking radii the combined second-order terms over 1/120 s
	# are below 0.4 mm, including Skein's acceleration around Vela.
	var now_source := System.F.add(flight, focus.velocity_mps, focus.pending_s)
	var now_target := System.F.add(target, peer.velocity_mps, peer.pending_s)
	var same_tick := System.F.add(now_target, now_source, -1.0)
	var disagreement := System.F.norm(System.F.add(same_tick, row.position_m, -1.0))
	print("PASS simultaneous position difference ", disagreement, " m")
	check("pair.simultaneous", disagreement < 0.001, true)
	await press(KEY_M)
	await click("Nav/Save")
	await click("Nav/Backup")
	check("pair.restore", initial == app.session.line.snapshot(), true)
	check("pair.separate", _separate(), true)

extends "res://tests/paired_orbit.gd"
## Fly the same eight-part stack a player can build. The first flight keeps
## running after Save. Only the second process uses Restore during the burn.
const STACK := ["pod", "hydrogen_225", "oxygen_225", "sundew_225", "split_320",
	"methane_320", "oxygen_320", "juniper_320"]
const REFERENCE := "user://alder-measurements.bin"
const END := 580.375


func _near(tag: String, actual: float, expected: float, tolerance := 1e-8) -> void:
	check(tag, absf(actual - expected) <= tolerance, true)
	if absf(actual - expected) > tolerance:
		printerr(tag, " expected ", expected, " actual ", actual, " tolerance ", tolerance)


func _assemble() -> void:
	if not await _build("Alder", STACK.slice(1, 4)):
		return
	var overlay = app.panels.Workshop.popup
	await click("Workshop/Inspector/Adjust")
	await click("Workshop/Inspector/Enabled")
	await click("Workshop/Analysis")
	var heading: Label = overlay._head
	var width := heading.get_theme_font("font").get_string_size(heading.text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, heading.get_theme_font_size("font_size")).x
	check("alder.title_clear", heading.position.x + width <= overlay.get_node("Vacuum").position.x, true)
	var feeds: Rect2 = overlay.get_node("Feeds").get_rect()
	var vacuum: Rect2 = overlay.get_node("Vacuum").get_rect()
	var loads: Rect2 = overlay.get_node("Loads").get_rect()
	check("alder.actions_clear", not (loads.intersects(vacuum) or loads.intersects(feeds) or vacuum.intersects(feeds)), true)
	await click("Workshop/Overlay/Feeds")
	var status: Label = overlay.get_node_or_null("FeedCard/Status")
	check("alder.motor_off", status != null and status.text == "Engine isolated", true)
	await click("Workshop/Overlay/Close")
	await click("Workshop/Undo")
	await click("Workshop/Inspector/Prev")
	await click("Workshop/Inspector/Adjust")
	await click("Workshop/Inspector/Enabled")
	await click("Workshop/Analysis")
	await click("Workshop/Overlay/Feeds")
	check("alder.closed", overlay.get_node("FeedCard/Reason1").text.contains("closed"), true)
	await capture("cryo_closed")
	await click("Workshop/Overlay/Close")
	await click("Workshop/Undo")
	# A partially filled oxidizer has enough to start. Identify the
	# shortage without closing either line or changing staging.
	await text_in("Workshop/Inspector/Fill", "50")
	await click("Workshop/Inspector/Apply")
	await click("Workshop/Analysis")
	await click("Workshop/Overlay/Feeds")
	var explanation: String = overlay.get_node("FeedCard/Note").text
	check("alder.imbalance", explanation.contains("500.00 kg hydrogen")
		and explanation.contains("3000.00 kg oxygen"), true)
	await capture("cryo_balance")
	await click("Workshop/Overlay/Back")
	await click("Workshop/Overlay/Vacuum")
	check("alder.partial_load", overlay.get_node("Budget/Usable").text, "3500.00 kg")
	check("alder.trapped", overlay.get_node("Budget/Trapped").text, "500.00 kg")
	await click("Workshop/Overlay/Close")
	await click("Workshop/Undo")
	await click("Workshop/Inspector/Next")
	await click("Workshop/Inspector/Stages")
	await click("Workshop/Inspector/Later")
	var plan = app.session.library.bench
	check("alder.sundew", plan.item(4).stage, 1)
	await click("Workshop/Inspector/Attach")
	await click("Workshop/Browse/ClearFilters")
	if not await _attach("split_320", 1):
		return
	await click("Workshop/Browse/Sets")
	await click("Workshop/Overlay/juniper_320")
	check("alder.set", app.panels.Workshop.shelf.results.map(func(p): return p.id), STACK.slice(5))
	for i in 3:
		await click("Workshop/Browse/Part%d" % i)
		await click("Workshop/Inspector/Below")
		await text_in("Workshop/Inspector/Ignition", "0")
		await click("Workshop/Inspector/Commit")
		check("alder.attach." + STACK[5 + i], plan.item(plan.selected).part_id, STACK[5 + i])
	await click("Workshop/Frame")
	var stats: Dictionary = app.panels.Workshop.stats
	check("alder.order", plan.resolved().parts.map(func(p): return p.part_id), STACK)
	check("alder.stages", [plan.item(8).stage, plan.item(4).stage, plan.item(5).stage], [0, 1, 1])
	_near("alder.mass", stats.mass_kg, 39687.91)
	check("alder.clear", stats.problems, [])
	if failed:
		return
	await capture("cryo_stack")
	await click("Workshop/Analysis")
	await capture("cryo_estimates")
	await click("Workshop/Overlay/Vacuum")
	check("alder.first", overlay.get_node("Budget/Stages/Rows/Delta0").text, "4510 m/s")
	check("alder.second", overlay.get_node("Budget/Stages/Rows/Delta1").text, "7131 m/s")
	check("alder.usable", overlay.get_node("Budget/Usable").text, "35350.00 kg")
	await capture("cryo_stages")
	await click("Workshop/Overlay/Close")
	await click("Workshop/SaveDesign")
	await click("Nav/Save")
	check("alder.save", FileAccess.file_exists(app.slot + ".workshop"), true)


func _sensors(tag: String, stages: int) -> void:
	var before: Dictionary = line.snapshot()
	await click("Range/Measure")
	await click("Range/Report/Propellants")
	await click("Range/Report/Mixtures/Vacuum")
	var card = app.get_node("Range/Report/Mixtures/Budget")
	check(tag + ".stages", card.get_node("Stages/Rows").has_node("Delta%d" % (stages - 1)), true)
	check(tag + ".only_attached", card.get_node("Stages/Rows").has_node("Delta%d" % stages), false)
	check(tag + ".vacuum", card.get_node("Total").text, "%.0f m/s" % line.active().propellants().vacuum.dv_mps)
	await capture(tag)
	await click("Range/Report/Mixtures/Stores")
	check(tag + ".inventory", app.has_node("Range/Report/Mixtures/Vacuum"), true)
	await click("Range/Report/Close")
	check(tag + ".read_only", line.snapshot() == before, true)


func _ascent() -> void:
	await click("Nav/Restore")
	check("cryo.loaded", app.session.library.bench.title, "Alder")
	await click("Workshop/Fly")
	line = app.session.line
	check("cryo.range", app.page, "Range")
	if failed:
		return
	check("cryo.filled", line.active().propellants().contents_kg,
		{"hydrogen": 1000.0, "oxygen": 27600.0, "methane": 6750.0})
	await click("Range/Power/Guide")
	await click("Range/Time/Speed0")
	check("cryo.guidance", line.computer().active(), true)
	# Automatic playback can advance a few ticks before Pause on a slow GPU.
	await _jump(String.num(60.0 - line.clock_s, 16))
	var booster: Dictionary = line.active().propellants()
	_near("cryo.first_mass", line.active().state.burned_kg, 240.0 * (60.0 - 0.39 + 0.068 * 0.39 / 2.0), 1e-6)
	_near("cryo.first_ratio", (6750.0 - booster.contents_kg.methane) * 3.2,
		27600.0 - booster.contents_kg.oxygen)
	check("cryo.isolated", booster.contents_kg.hydrogen, 1000.0)
	_near("cryo.still_usable", booster.vacuum.usable_kg + line.active().state.burned_kg, 35350.0)
	await _sensors("cryo_climb", 2)
	await _jump("65")
	check("cryo.split", line.pieces().size(), 2)
	if failed:
		return
	check("cryo.released", line.pieces()[1].state.fuel_kg < 1e-7, true)
	check("cryo.no_methane", not line.active().propellants().contents_kg.has("methane"), true)
	check("cryo.sundew", line.active().state.thrust_n > 0.0, true)
	await capture("cryo_release")
	await _jump("375")
	var s: Dictionary = line.active().state
	check("cryo.arrival", line.computer().status, "Orbit established")
	check("cryo.orbit", s.periapsis_m > 80000.0 and absf(s.periapsis_m - 150000.0) < 3000.0
		and absf(s.apoapsis_m - 150000.0) < 3000.0, true)
	check("cryo.cut", s.thrust_n, 0.0)
	var stores: Dictionary = line.active().propellants()
	_near("cryo.balance", stores.contents_kg.hydrogen * 6.0, stores.contents_kg.oxygen)
	_near("cryo.both_bodies", line.mass_kg() + s.burned_kg + line.pieces()[1].state.burned_kg, 39687.91)
	_near("cryo.reserve", stores.vacuum.usable_kg, 7000.0 - s.burned_kg)
	_near("cryo.delta", stores.vacuum.dv_mps, 4500.0 * log(s.mass_kg / 1805.0))
	print("ORBIT ", s.periapsis_m, " ", s.apoapsis_m, " ", stores.contents_kg, " ", stores.vacuum.dv_mps)
	await _sensors("cryo_reserve", 1)
	await click("Range/Map")
	await capture("cryo_orbit")


func _open_burn() -> void:
	await press(KEY_N)
	_planner = app.get_node("Range/Planner")
	await _settle()


func _advance_burn(dt: float) -> void:
	await text_in(_path("Interval"), String.num(dt, 16))
	await _desk("Advance")


func _sample() -> Dictionary:
	var s: Dictionary = line.active().state
	var read: Dictionary = line.active().propellants()
	return {"tick": s.tick, "position": s.position_m.duplicate(), "velocity": s.velocity_mps.duplicate(),
		"burned": s.burned_kg, "impulse": s.impulse_ns, "stock": read.contents_kg,
		"usable": read.vacuum.usable_kg, "dv": read.vacuum.dv_mps, "thrust": s.thrust_n,
		"periapsis": s.periapsis_m, "apoapsis": s.apoapsis_m}


# The reference recorder starts from the armed, pre-ignition orbit. The
# second recorder sees only the live range loaded by the Restore button.
# Neither sends commands to the UI run. Store measurements, never a save.
func _tick_state(s: Dictionary) -> Array:
	return [s.tick, s.position_m, s.velocity_mps, s.attitude_q, s.angular_rps, s.burned_kg,
		s.impulse_ns, s.thrust_n, s.flow_kg_s, s.parts[1].fuel_kg, s.parts[2].fuel_kg,
		s.parts[3].spool, s.controls.throttle]


func _ticks(tag: String, origin: Dictionary) -> Array:
	var copy := Line.new()
	check(tag + ".fork", copy.restore(origin), true)
	if copy.clock_s < line.clock_s:
		check(tag + ".ignition", copy.advance_to(560.0), true)
		check(tag + ".spool_up", copy.advance_to(line.clock_s), true)
	check(tag + ".record_start", _tick_state(copy.active().state), _tick_state(line.active().state))
	var samples := []
	if failed:
		return samples
	var hz: int = copy.active().state.hz
	for tick in range(copy.active().state.tick + 1, roundi(END * hz) + 1):
		if not copy.advance_to(float(tick) / hz):
			check(tag + ".advance." + str(tick), false, true)
			printerr(copy.reason)
			break
		if copy.active().state.tick != tick:
			check(tag + ".tick", copy.active().state.tick, tick)
			break
		samples.append(_tick_state(copy.active().state).duplicate(true))
	return samples


func _continue(tag: String, origin: Dictionary) -> Dictionary:
	var mid := _sample()
	var ticks := _ticks(tag, origin)
	if failed:
		return {}
	await _advance_burn(1.0 / 120.0)
	var next := _sample()
	check(tag + ".next_tick", next.tick, mid.tick + 1)
	check(tag + ".first_record", _tick_state(line.active().state), ticks.front())
	await _advance_burn(END - line.clock_s)
	var end := _sample()
	check(tag + ".once", _planner.reading.history.size(), 1)
	if failed:
		return {}
	var receipt: Dictionary = _planner.reading.history.front()
	check(tag + ".complete", receipt.outcome, "Maneuver complete")
	check(tag + ".end", line.clock_s, END)
	check(tag + ".trajectory", _tick_state(line.active().state), ticks.back())
	check(tag + ".retired", line.pieces()[1].state.fuel_kg < 1e-7, true)
	_near(tag + ".debit", end.burned - mid.burned, mid.usable - end.usable)
	return {"mid": mid, "next": next, "end": end, "receipt": receipt, "ticks": ticks}


func _fly() -> void:
	await _ascent()
	if failed:
		return
	await _open_burn()
	var start := _sample()
	await text_in(_path("Epoch"), "560")
	await text_in(_path("Forward"), "40")
	await text_in(_path("Normal"), "9")
	await _desk("Apply")
	var ideal := (1805.0 + float(start.usable)) * (1.0 - exp(-41.0 / 4500.0))
	_near("cryo.ideal", _planner.trace.fuel_kg, ideal)
	await text_in(_path("Horizon"), "100")
	await _desk("Preview")
	var rehearsal: Dictionary = _planner.trace
	check("cryo.rehearsed", rehearsal.status, "Maneuver complete")
	check("cryo.untouched", _sample() == start, true)
	await _desk("Arm")
	var armed: Dictionary = line.snapshot()
	await _desk("ToNode")
	await _advance_burn(0.375)
	check("cryo.mid", line.clock_s, 560.375)
	check("cryo.firing", _planner.reading.status, "Firing")
	var s: Dictionary = line.active().state
	var q: float = s.thrust_n / 180000.0
	check("cryo.partial", q > 0.0 and q < 1.0, true)
	_near("cryo.part_load", s.flow_kg_s, 40.0 * q * (1.0 + 0.128 * (1.0 - q)))
	await _desk("Results")
	await capture("cryo_midburn")
	await click("Nav/Save")
	var result := await _continue("continuous", armed)
	if failed:
		return
	var end: Dictionary = result.end
	var used: float = result.receipt.used_kg
	check("cryo.real_loss", used > ideal, true)
	check("cryo.predicted", used, rehearsal.fuel_kg)
	check("cryo.integral", end.impulse - start.impulse, rehearsal.impulse_ns)
	_near("cryo.burn_mass", end.burned - start.burned, used)
	_near("cryo.hydrogen", start.stock.hydrogen - end.stock.hydrogen, used / 7.0)
	_near("cryo.oxygen", start.stock.oxygen - end.stock.oxygen, used * 6.0 / 7.0)
	_near("cryo.usable", start.usable - end.usable, used)
	_near("cryo.delta_cost", start.dv - end.dv, 4500.0 * log((1805.0 + start.usable) / (1805.0 + end.usable)))
	print("BURN ", used, " ", end.impulse - start.impulse, " ", end.stock, " ", end.dv)
	var file := FileAccess.open(REFERENCE, FileAccess.WRITE)
	file.store_var(result)
	file.close()


func _resume_burn() -> void:
	await click("Nav/Restore")
	line = app.session.line
	check("cryo.restored", app.page == "Range" and line.clock_s == 560.375, true)
	check("cryo.comparison", FileAccess.file_exists(REFERENCE), true)
	if failed:
		return
	var file := FileAccess.open(REFERENCE, FileAccess.READ)
	var reference: Dictionary = file.get_var()
	file.close()
	await _open_burn()
	check("cryo.restored_firing", _planner.reading.status, "Firing")
	var result := await _continue("resumed", line.snapshot())
	if failed:
		return
	for sample in ["mid", "next", "end"]:
		for field in reference[sample]:
			check("cryo.%s.%s" % [sample, field], result[sample][field], reference[sample][field])
	check("cryo.receipt", result.receipt == reference.receipt, true)
	check("cryo.reference_count", reference.ticks.size(), 2400)
	check("cryo.samples", result.ticks.size(), 2400)
	if failed:
		return
	var divergence := -1
	for i in result.ticks.size():
		if reference.ticks[i] != result.ticks[i]:
			divergence = result.ticks[i][0]
			break
	check("cryo.first_divergent_tick", divergence, -1)
	await _desk("Results")
	await capture("cryo_receipt")
	await _desk("Return")
	await click("Nav/Save")
	await click("Nav/Restore")
	line = app.session.line
	check("cryo.persisted", _sample() == result.end, true)
	check("cryo.one_receipt", line.burns().view(line.active()).history.size(), 1)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://alder.json"
	root.add_child(app)
	await process_frame
	var args := OS.get_cmdline_user_args()
	var phase := args[0] if args else "cryo_build"
	check(phase + ".boot", app.name, "Sandbox")
	match phase:
		"cryo_build": await _assemble()
		"cryo_fly": await _fly()
		"cryo_resume": await _resume_burn()
		_: check("unknown_phase", false, true)
	print("DONE ", count)
	quit(1 if failed else 0)

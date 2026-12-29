extends SceneTree
## After release, the next gravity step brings Spire back onto the pad.
## Compare the solver callback, flight log, deck and restored checkpoints.
const Workshop = preload("res://core/flightline/workshop.gd")
const Wire = preload("res://core/storage/wire.gd")
const Deck = preload("res://client/flightline/deck.gd")
const Rigid = preload("res://tests/rigid.gd")
const HZ := 120.0
const START := [{"kind": "On pad", "body": 0, "time": 0.0}]
const TOTAL := 5 * 32 + 1 + 3 * 8 + 1
var deck := Deck.new()
var ids := {}
var count := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected and not ids.has(id)
	ids[id] = true
	failed += int(not ok)
	count += 1
	print("CASE ", JSON.stringify({"id": "RETURN35." + id, "actual": actual,
		"expected": expected, "ok": ok, "tolerance": 0.0}, "", true, true))


# Same exact numeric envelope as client/storage/local_record.gd, kept in memory.
func _reopen(tag: String, data: Dictionary) -> Workshop:
	var encoded = Wire.encode(data)
	var decoded = Wire.decode(JSON.parse_string(JSON.stringify(encoded, "", true, true)))
	var restored := Workshop.new()
	var ok := restored.restore(decoded)
	check(tag, [ok, decoded == data, Wire.encode(restored.snapshot()) == encoded], [true, true, true])
	return restored if ok else null


func _contact(tag: String, tick: int, automatic: bool, sum_sign: int, product_sign := 0) -> void:
	var before := (tick - 1) / HZ
	var middle := (tick - 0.5) / HZ
	var cutoff := tick / HZ
	# Check which direction each alternative timestamp rounds. The clock's
	# integer tick divided by the frequency is the independent reference.
	var dt := 1.0 / HZ
	var start := (tick - 1) * dt
	check(tag + ".rounding", [int(signf(start + dt - cutoff)), int(signf(tick * dt - cutoff))],
		[sum_sign, product_sign])
	var shop := Workshop.new()
	var line := shop.line
	var launched := shop.rollout()
	check(tag + ".rollout", launched, true)
	if not launched:
		return
	var ship = line.active()
	var fuel: float = ship.state.fuel_kg
	check(tag + ".stock", [ship.state.name, ship.state.hz, ship.state.tick, ship.state.stage,
		ship.state.contact_count, line.current().epoch_s, line.pieces().size(), line.focus],
		["Spire", 120, 0, 0, 0, 0.0, 1, 0])
	# Secure before the first integrated step. Analytical support leaves contact_count
	# at zero, so after release the first gravity step must acquire contact again.
	check(tag + ".hold", line.command("cut") and line.command("secure") and line.advance_to(before), true)
	check(tag + ".held", [line.clock_s, ship.state.tick, ship.state.secured, ship.state.contact_count,
		line.current().events], [before, tick - 1, true, 0, START])
	check(tag + ".release", line.command("release")
		and line.command("secure_on_contact", 1.0 if automatic else 0.0), true)
	check(tag + ".ready", [ship.state.secured, ship.state.secure_on_contact, ship.state.contact_count,
		ship.state.thrust_n, line.control_owner(), line.burns().active()], [false, automatic, 0, 0.0, "manual", false])
	var prior := shop.snapshot()
	var kinds := ["On pad", "Touchdown"]
	var times := [0.0, cutoff]
	var bodies := [0, 0]
	if automatic:
		kinds.append("Secured")
		times.append(cutoff)
		bodies.append(0)

	check(tag + ".advance", line.advance_to(cutoff), true)
	var events: Array = line.current().events.duplicate(true)
	var landed := shop.snapshot()
	check(tag + ".clock", [line.clock_s, ship.state.elapsed_s, ship.state.tick, ship.state.partial_tick],
		[cutoff, cutoff, tick, 0.0])
	check(tag + ".contact", [ship.state.contact_count > 0, ship.state.secured,
		ship.state.anchor.get("tick", -1), ship.state.fuel_kg], [true, automatic, tick if automatic else -1, fuel])
	check(tag + ".order", events.map(func(e): return e.kind), kinds)
	check(tag + ".bodies", events.map(func(e): return e.body), bodies)
	check(tag + ".cutoff", events.map(func(e): return e.time), times)
	check(tag + ".no_future", events.all(func(e): return e.time <= line.clock_s), true)
	deck.present(shop)
	var label: Label = deck.get_node("Time")._status
	var message := "Primary    /    T+ %.2f s    /    %s" % [cutoff, kinds.back()]
	check(tag + ".latest", [label.text, label.tooltip_text], [message, message])
	check(tag + ".read_only", shop.snapshot() == landed, true)
	check(tag + ".repeat", line.advance_to(cutoff) and line.advance(0.0) and shop.snapshot() == landed, true)
	check(tag + ".backwards", not line.advance_to(middle) and shop.snapshot() == landed, true)

	_observer(tag, tick, prior, shop, kinds, times)
	_partitions(tag, tick, automatic, prior, landed, events)


# The range sorts events by timestamp. Check source order and time before
# this sort, then compare the two bodies after the same physical tick.
func _observer(tag: String, tick: int, prior: Dictionary, shop: Workshop, kinds: Array, times: Array) -> void:
	var raw := _reopen(tag + ".raw_load", prior)
	if not raw:
		return
	var actor = raw.line.active()
	var observed := []
	check(tag + ".raw_step", actor.advance_to_tick(tick, 0.0,
		func(kind, time): observed.append({"kind": kind, "time": time})), true)
	check(tag + ".raw_order", observed.map(func(e): return e.kind), kinds.slice(1))
	check(tag + ".raw_cutoff", observed.map(func(e): return e.time), times.slice(1))
	check(tag + ".raw_body", actor.snapshot() == shop.line.active().snapshot(), true)
	var events: Array = shop.line.current().events
	var label: Label = deck.get_node("Time")._status
	print("PAIR35 ", JSON.stringify({"tag": tag, "cutoff_s": tick / HZ, "raw": observed, "recorded": events,
		"wire_times": Wire.encode(events.map(func(e): return e.time)), "latest": label.text}, "", true, true))


# Stop with half of the contact tick pending. Compare that restart and
# one jump through contact with the uninterrupted flight at both endpoints.
func _partitions(tag: String, tick: int, automatic: bool, prior: Dictionary,
		landed: Dictionary, events: Array) -> void:
	var middle := (tick - 0.5) / HZ
	var cutoff := tick / HZ
	var end := (tick + 1) / HZ
	var split := _reopen(tag + ".split_load", prior)
	if not split:
		return
	check(tag + ".half", split.line.advance_to(middle), true)
	var s: Dictionary = split.line.active().state
	check(tag + ".pending", [split.line.clock_s, s.tick, s.partial_tick, s.contact_count, s.secured,
		s.secure_on_contact, split.line.current().events], [middle, tick - 1, 0.5, 0, false, automatic, START])
	var resumed := _reopen(tag + ".pending_load", split.snapshot())
	if not resumed:
		return
	check(tag + ".split_exact", resumed.line.advance_to(cutoff) and resumed.snapshot() == landed, true)
	var loaded := _reopen(tag + ".landed_load", landed)
	var jump := _reopen(tag + ".jump_load", prior)
	if not loaded or not jump:
		return
	check(tag + ".beyond", loaded.line.advance_to(end) and jump.line.advance_to(end), true)
	check(tag + ".one_shot", [jump.line.clock_s, jump.line.active().state.tick,
		jump.snapshot() == loaded.snapshot(), jump.line.current().events.slice(0, events.size()) == events],
		[end, tick + 1, true, true])


# The reference motor draws 4 kg/s immediately. Give it just enough fuel
# to stop at a known point in tick 36, without other forces or contacts.
func _depletion(tag: String, duration: float, expected: float) -> void:
	var stock := 4.0 * duration
	var parts := [
		{"id": 1, "part_id": "bus", "parent": 0, "transform": Transform3D.IDENTITY},
		{"id": 2, "part_id": "tank", "parent": 1, "fill": stock / 12.0,
			"transform": Transform3D(Basis.IDENTITY, Vector3.UP)},
		{"id": 3, "part_id": "fixed", "parent": 1, "transform": Transform3D(Basis.IDENTITY, Vector3.DOWN)}]
	var actor := Rigid.Craft.new(Rigid.Reference)
	var ready := actor.configure({"parts": parts}, {"environment": Rigid.VACUUM,
		"position_m": [0.0, 1800000.0, 0.0], "hz": int(HZ)}) and actor.advance_to_tick(35)
	check(tag + ".setup", ready, true)
	if not ready:
		return
	var s := actor.state
	check(tag + ".stock", [s.tick, s.fuel_kg, s.burned_kg], [35, stock, 0.0])
	actor.stage()
	check(tag + ".ignite", actor.command("throttle", 1.0)
		and actor.command("analysis", 1.0) and actor.record_loads(true), true)
	var observed := []
	check(tag + ".advance", actor.advance_to_tick(36, 0.0,
		func(kind, time): observed.append([kind, time])), true)
	check(tag + ".fuel", [s.elapsed_s, s.fuel_kg, s.burned_kg], [36.0 / HZ, 0.0, stock])
	check(tag + ".event", observed, [["Fuel depleted", expected]])
	# The motor's peak load belongs to the powered step. The final sample
	# must still see any remaining unpowered step, however short.
	var motor := actor.inspect(3, false)
	check(tag + ".peak", [motor.peak_load_n > 0.0, motor.peak_load_s], [true, expected])
	var sample: Dictionary = actor.load_observation().sample
	var dt := 1.0 / HZ
	check(tag + ".sample", [sample.live, sample.tick, sample.dt_s, sample.at_s],
		[true, 36, dt if duration == dt else dt - duration, 36.0 / HZ])


func _run() -> void:
	root.add_child(deck)
	await process_frame
	_contact("carry", 36, true, 1)
	_contact("neighbor", 35, true, 0)
	_contact("unarmed", 36, false, 1)
	# An analytical hold reproduces the late sum after hours of flight.
	_contact("return", 2015286, true, 1)
	# At tick 23 the product and the final sum both round down. The
	# displayed order is correct even when both timestamps miss the tick.
	_contact("product", 23, true, -1, -1)
	var dt := 1.0 / HZ
	# One binary64 step below dt. Although the motor stops early, the
	# rounded sum at this tick puts its reported time beyond the clock.
	var early := dt - pow(2.0, -59.0)
	check("fuel.rounding", [early < dt, 35 * dt + early > 36.0 / HZ], [true, true])
	_depletion("fuel.terminal", dt, 36.0 / HZ)
	_depletion("fuel.early", early, 36.0 / HZ)
	_depletion("fuel.half", dt * 0.5, 35.5 / HZ)
	await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	deck.queue_free()
	await process_frame
	await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	await process_frame
	check("complete", [count, ids.size()], [TOTAL - 1, TOTAL - 1])
	print("DONE ", count)
	quit(0 if failed == 0 and count == TOTAL and ids.size() == TOTAL else 1)

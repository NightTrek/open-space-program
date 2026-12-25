extends SceneTree
# Integrated clocks, physical custody and cross-version restores.
const Fleet = preload("res://core/program/fleet.gd")
var count := 0
var failed := false


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "VOYAGE." + id, "ok": ok, "actual": actual, "expected": expected}))


func disk(state: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(state, "", true, true))


func _initialize() -> void:
	var f := Fleet.new()
	if not f.has_method("trade"):
		check("exchange_connected", false, true)
		quit(1)
		return
	load_and_fly(f)
	check_clock()
	check_custody()
	check_vacuum_history()
	print("DONE ", count)
	quit(1 if failed else 0)


func load_and_fly(f) -> void:
	check("yard", f.add(f.draft), true)
	var vessel: String = f.pod_tag(0)
	var start: float = f.active().state.mass_kg
	check("stock", f.exchange.cargo_g(vessel), 200000)
	check("on_deck", f.exchange.state.pods[vessel].port, "cairn")
	check("unload", f.trade("unload", [vessel, 125000]).ok, true)
	check("mass_debit", f.active().state.mass_kg, start - 125.0)
	check("blueprint_unchanged", f.design().payload_kg, 900)
	check("physical_payload", f.active().state.design.payload_kg, 775)
	var loaded := Fleet.new()
	check("restored_pod", loaded.restore(disk(f.snapshot())), true)
	check("refill", f.trade("refill", [vessel, "filters", 125000]).ok, true)
	check("restored_mass", f.active().state.mass_kg, start)
	check("launch", f.command("launch"), true)
	f.advance(500.0)
	check("at_orbit", f.active().state.phase, "orbit")
	check("in_transit", f.exchange.state.pods[vessel].port, "")
	check("no_spoof", f.trade("locate", [vessel, "loom"]).ok, false)
	check("no_warehouse_teleport", f.trade("unload", [vessel, 0]).ok, false)
	var sale: Dictionary = f.trade("accept", [vessel, "loom", 3, -1, true, 0])
	check("book", sale.ok, true)
	if not sale.ok: return
	check("premature", f.trade("deliver", [sale.id, 0]).ok, false)
	check("no_early_cash", f.exchange.state.balance_mcr.carrier, 0)
	check("station_altitude", absf(f.loom.state.altitude_m - 200000.0) < 0.001, true)
	var before: Dictionary = f.snapshot()
	var prediction: Dictionary = f.rendezvous()
	check("solution", prediction.get("reason", ""), "")
	check("no_change", f.snapshot() == before, true)
	if not prediction.ok: return
	check("assign", f.schedule(prediction.nodes), true)
	var wait_s: float = f.queue().remaining_s(f.active())
	f.advance(wait_s * 0.5)
	check("midpoint", f.queue().pending(), true)
	var middle := Fleet.new()
	check("mid_restore", middle.restore(disk(f.snapshot())), true)
	if not middle.active(): return
	check("preserved_plan", middle.queue().pending(), true)
	var rest: float = middle.queue().remaining_s(middle.active())
	middle.advance(rest)
	f.advance(wait_s * 0.5)
	check("finished", f.queue().pending(), false)
	check("same_fuel", absf(middle.active().state.mass_kg - f.active().state.mass_kg) < 0.00001, true)
	check("same_tick", middle.active().state.tick, f.active().state.tick)
	check("same_phase", absf(middle.loom.state.angle_rad - f.loom.state.angle_rad) < 1e-8, true)
	var rel: Dictionary = f.relative()
	check("actual_approach", absf(rel.distance_m - 1000.0) < 1.0, true)
	check("match_velocity", rel.relative_mps < 0.01, true)
	check("still_aboard", f.exchange.cargo_g(vessel), 200000)
	check("no_unlocked_delivery", f.trade("deliver", [sale.id, 0]).ok, false)
	check("station_clock", f.loom.state.tick, f.active().state.tick)
	check("market_clock", f.exchange.state.clock_s, floori(f.clock_s))
	if not f.has_method("begin_approach"):
		check("joint_controller", false, true)
		return
	var initial_mass: float = f.active().state.mass_kg
	check("engage", f.begin_approach(), true)
	f.advance(25.0)
	check("in_motion", f.pair().active and not f.pair().state.locked, true)
	check("no_clearance", f.port(0), "")
	var approach := Fleet.new()
	check("resume_approach", approach.restore(disk(f.snapshot())), true)
	if not approach.active(): return
	approach.advance(600.0)
	check("coupled", approach.pair().state.locked, true)
	check("occupied", approach.port(0), "loom")
	check("propellant", approach.active().state.mass_kg < initial_mass, true)
	check("lock_only_once", approach.logbook.filter(func(e): return e.event == "Locked").size(), 1)
	check("independent_clock", absf(approach.loom.state.elapsed_s - approach.clock_s) < 0.01, true)
	var rest_mass: float = approach.active().state.mass_kg + approach.loom.state.mass_kg
	var partial: Dictionary = approach.trade("deliver", [sale.id, 150000])
	check("partial", partial.ok, true)
	check("credit", approach.exchange.state.balance_mcr.carrier, 450000)
	check("still_escrow", approach.exchange.totals().escrow_mcr, 150000)
	check("remaining", approach.exchange.cargo_g(vessel), 50000)
	check("inventory_to_mass", approach.loom.state.mass_kg, 100150.0)
	check("mass_sum", absf(approach.active().state.mass_kg + approach.loom.state.mass_kg - rest_mass) < 0.00001, true)
	var secured := Fleet.new()
	check("save_while_locked", secured.restore(disk(approach.snapshot())), true)
	if not secured.active(): return
	check("locked_restored", secured.pair().state.locked, true)
	check("complete", secured.trade("deliver", [sale.id, 0]).ok, true)
	check("one_credit", secured.exchange.state.balance_mcr.carrier, 600000)
	check("zero_escrow", secured.exchange.totals().escrow_mcr, 0)
	check("duplicate", secured.trade("deliver", [sale.id, 0]).ok, false)
	check("still_one", secured.exchange.state.balance_mcr.carrier, 600000)
	check("no_air_gap", secured.relative().distance_m > 6, true)
	check("physical_lock", secured.command("return"), false)
	check("undock", secured.proximity_command("undock"), true)
	check("released", secured.port(0), "")
	check("free", secured.proximity_command("cancel"), true)
	var start_gap: float = secured.relative().distance_m
	secured.advance(10.0)
	check("moving_away", secured.relative().distance_m > start_gap, true)
	check("no_late_duplicate", secured.exchange.state.balance_mcr.carrier, 600000)
	check("deorbit", secured.command("return"), true)
	secured.advance(4000.0)
	check("recovery", secured.active().state.phase, "landed")
	check("home", secured.port(0), "cairn")
	check("empty_capsule", secured.active().state.mass_kg, 700.0)
	check("deposited", secured.loom.state.mass_kg, 100200.0)
	check("roundtrip", Fleet.new().restore(disk(secured.snapshot())), true)
	var corrupt := before.duplicate(true)
	corrupt.ships[0].mass_kg -= 1
	var guard: Dictionary = f.snapshot()
	check("mass_corrupt", f.restore(corrupt), false)
	check("kept", f.snapshot() == guard, true)
	corrupt = before.duplicate(true)
	corrupt.exchange.clock_s = "@0"
	check("clock_corrupt", f.restore(corrupt), false)
	check("unchanged", f.snapshot() == guard, true)
	var downgraded := before.duplicate(true)
	downgraded.schema = "vela-fleet/1"
	var migration := Fleet.new()
	var valid_guard: Dictionary = migration.snapshot()
	check("reject_relabelled", migration.restore(disk(downgraded)), false)
	check("unchanged_after_relabel", migration.snapshot() == valid_guard, true)
	var legacy := before.duplicate(true)
	for key in before.keys():
		if key not in ["schema", "clock_s", "draft", "plans", "ships", "selected", "logbook"]:
			legacy.erase(key)
	legacy.schema = "vela-fleet/1"
	var upgraded := Fleet.new()
	check("migrate", upgraded.restore(disk(legacy)), true)
	check("migrated_cargo", upgraded.exchange.cargo_g(vessel), 200000)
	check("migrated_place", upgraded.exchange.state.pods[vessel].port, "")
	check("migrated_time", upgraded.clock_s, before.clock_s)
	check("store_current", upgraded.snapshot().schema, "vela-fleet/6")
	var old_market := before.duplicate(true)
	for key in ["crew", "research", "services", "campaign"]:
		old_market.erase(key)
	old_market.erase("air")
	old_market.erase("network")
	old_market.erase("sorties")
	old_market.erase("site")
	old_market.schema = "vela-fleet/2"
	var imported := Fleet.new()
	check("upgrade_v2", imported.restore(disk(old_market)), true)
	check("upgrade_v2_cash", imported.exchange.totals().escrow_mcr, 600000)
	check("upgrade_v2_free", imported.route().active(), false)
	check("upgrade_v2_stock", imported.exchange.cargo_g(vessel), 200000)
	var custom := [{"offset_s": 100.0, "tangential_mps": 50.0, "radial_mps": 0.0}]
	check("assign_second", upgraded.schedule(custom), true)
	check("manual", upgraded.command("pitch", 35.0), true)
	check("cancelled", upgraded.queue().pending(), false)
	check("clone", upgraded.add(upgraded.draft), true)
	check("distinct_tags", upgraded.pod_tag(0) != upgraded.pod_tag(1), true)
	check("independent_inventory", upgraded.exchange.cargo_g(upgraded.pod_tag(1)), 200000)


func check_clock() -> void:
	for steps in [1, 120, 288]:
		var f := Fleet.new()
		f.add(f.draft)
		var tag := f.pod_tag(0)
		var sale := f.trade("accept", [tag, "cairn", 3, 1, true, 200000])
		var key := "deadline_%d." % steps
		for i in steps:
			f.advance(2.0 / steps)
			if i == floori(steps / 3.0):
				check(key + "restore", f.restore(disk(f.snapshot())), true)
		check(key + "seconds", f.clock_s, 2.0)
		check(key + "whole", f.exchange.state.clock_s, 2)
		check(key + "expired", f.trade("deliver", [sale.id, 0]).ok, false)
		check(key + "unpaid", f.exchange.state.balance_mcr.carrier, 0)
		check(key + "refunded", f.exchange.totals().escrow_mcr, 0)
		check(key + "save", Fleet.new().restore(disk(f.snapshot())), true)
	var old := Fleet.new()
	old.add(old.draft)
	old.advance(0.1)
	var broken := old.snapshot()
	broken.clock_error = 300.0
	check("corrupt_accumulator", Fleet.new().restore(broken), false)


func check_custody() -> void:
	var f := Fleet.new()
	f.add(f.draft)
	var vessel := f.pod_tag(0)
	f.exchange.locate("move/2", vessel, "cairn")
	var restored := Fleet.new()
	check("old_receipt", restored.restore(disk(f.snapshot())), true)
	restored.command("launch")
	restored.advance(500.0)
	check("collision_flew", restored.active().state.phase, "orbit")
	check("left_depot", restored.exchange.state.pods[vessel].port, "")
	check("no_remote_stock", restored.trade("unload", [vessel, 150000]).ok, false)
	check("old_receipt_intact", restored.exchange.state.receipts["move/2"].kind, "locate")
	check("movement_saved", Fleet.new().restore(disk(restored.snapshot())), true)
	restored.exchange.locate("bad/location", vessel, "cairn")
	check("no_stale_ledger_handover", restored.trade("unload", [vessel, 50000]).ok, false)
	var empty := Fleet.new()
	empty.add(empty.draft)
	empty.trade("unload", [vessel, 0])
	empty.command("launch")
	empty.advance(500.0)
	empty.exchange.lose("bad/lost", vessel)
	check("live_lost", Fleet.new().restore(disk(empty.snapshot())), false)
	var station := Fleet.new().snapshot()
	station.loom.altitude_m = 0.0
	station.loom.horizontal_mps = 0.0
	station.loom.vertical_mps = 0.0
	station.loom.phase = "landed"
	check("station_stopped", Fleet.new().restore(disk(station)), false)


func check_vacuum_history() -> void:
	# A flight launched after a different number of dispatch frames can shift
	# the last bit of the computed circular apogee on an interplanetary coast.
	var consistent := true
	var loadable := true
	for frames in range(1, 25):
		var f := Fleet.new()
		for i in frames:
			f.advance(1.0 / 60.0)
		f.advance(500.0)
		f.advance(500.0)
		f.advance(6367268.68431384 - f.clock_s)
		if f.loom.state.max_altitude_m < f.loom.state.altitude_m:
			consistent = false
		if not Fleet.new().restore(disk(f.snapshot())):
			loadable = false
	check("station_coast_extrema", consistent, true)
	check("station_coast_reload", loadable, true)

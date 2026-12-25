extends SceneTree
# Campaign cargo crosses a real deck, never an estimated position.
const Fleet = preload("res://core/program/fleet.gd")
var count := 0
var failed := false


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "SERVICE." + id, "ok": ok, "actual": actual, "expected": expected}))


func disk(state: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(state, "", true, true))


func reject(id: String, f, s: Dictionary) -> void:
	var current: Dictionary = f.snapshot()
	check(id + ".reject", f.restore(disk(s)), false)
	check(id + ".intact", f.snapshot() == current, true)


func _initialize() -> void:
	var f = Fleet.new()
	if not f.has_method("create_plane"):
		check("flight_desk", false, true)
		quit(1)
		return
	check("no_active", f.aircraft.size(), 0)
	check("bad_origin", f.create_plane("survey", "unknown"), false)
	check("bad_lot", f.create_plane("air"), false)
	check("no_ghost", f.exchange.state.pods.size(), 0)
	f.advance(1.25)
	check("flight", f.create_plane(), true)
	check("index", f.air.selected, 0)
	var a = f.aircraft[0]
	check("aboard", a.state.payload_kg, 500.0)
	check("moored", a.state.secured, true)
	check("deck", f.air_port(0), "cairn")
	var tag := "air-1"
	var order: Dictionary = f.trade("accept", [tag, "shoal", 3, -1, true, 0])
	check("book", order.ok, true)
	check("reserve", f.exchange.totals().escrow_mcr, 1500000)
	check("no_early_delivery", f.air_operation("deliver").ok, false)
	check("guide", a.command("guide"), true)
	f.advance(48.0)
	check("airborne", a.state.surface, "air")
	check("no_berth", f.exchange.state.pods[tag].port, "")
	check("no_midair", f.trade("deliver", [order.id, 0]).ok, false)
	check("no_discard", f.trade("unload", [tag, 0]).ok, false)
	var before := a.snapshot() as Dictionary
	var saved: Dictionary = f.snapshot()
	var g = Fleet.new()
	check("restart", g.restore(disk(saved)), true)
	if not g.aircraft.size():
		quit(1)
		return
	check("resumed", g.aircraft[0].state.position_m, before.position_m)
	check("independent", g.create_plane("empty", "alder"), true)
	check("alder", g.air_port(1), "alder")
	check("zero", g.aircraft[1].state.payload_kg, 0.0)
	check("empty_stock", g.exchange.cargo_g("air-2"), 0)
	check("mixed", g.add(g.draft), true)
	check("launch", g.command("launch"), true)
	g.advance(122.0)
	check("stopped", g.aircraft[0].state.secured, true)
	check("arrived", g.air_port(0), "shoal")
	check("unchanged", g.air_port(1), "alder")
	check("rocket_moves", g.active().state.elapsed_s > 121, true)
	check("no_mix", g.cargo_kg(0), 200.0)
	var full: float = g.aircraft[0].state.mass_kg
	var part: Dictionary = g.trade("deliver", [order.id, 125000])
	check("partial", part.ok, true)
	check("less_mass", g.aircraft[0].state.mass_kg, full - 125.0)
	check("part_received", g.exchange.port_mass_g("shoal"), 125000)
	check("first_payment", g.exchange.state.balance_mcr.carrier, 375000)
	check("no_second_plane", g.air_operation("deliver").ok, false)
	g.air.selected = 0
	check("rest", g.air_operation("deliver").ok, true)
	check("final_cash", g.exchange.state.balance_mcr.carrier, 1500000)
	check("no_duplicate", g.air_operation("deliver").ok, false)
	check("all_stock", g.exchange.port_mass_g("shoal"), 500000)
	check("air_empty", g.aircraft[0].state.payload_kg, 0.0)
	check("air_ledger", g.aircraft[0].state.delivered_kg, 500.0)
	check("restore_paid", g.restore(disk(g.snapshot())), true)
	g.advance(1100.0)
	check("rocket_in_orbit", g.active().state.phase, "orbit")
	g.advance(86400.0 * 120)
	check("long_time", g.clock_s, 1.25 + 1270.0 + 86400.0 * 120)
	check("same_age", g.aircraft[0].state.elapsed_s, g.clock_s - 1.25)
	check("same_bill", g.exchange.state.balance_mcr.carrier, 1500000)
	check("market", g.exchange.state.clock_s, floori(g.clock_s))
	check("restored_after_jump", g.restore(disk(g.snapshot())), true)
	var broken: Dictionary = g.snapshot()
	broken.air.selected = 7
	reject("absent", g, broken)
	broken = g.snapshot()
	broken.air.models[0].payload_kg += 1
	reject("cargo", g, broken)
	broken = g.snapshot()
	broken.air.epochs[1] += 19.0
	reject("epoch", g, broken)
	broken = g.snapshot()
	broken.air.models.reverse()
	reject("order", g, broken)
	# All of these satisfy the aircraft's own mass ledger, yet contradict
	# the handover recorded at Shoal or the launch inventory at Cairn.
	broken = g.snapshot()
	broken.air.models[0].delivery_deck = "alder"
	reject("false_port", g, broken)
	broken = g.snapshot()
	broken.air.models[0].delivered_kg += 1
	broken.air.models[0].design.payload_kg += 1
	reject("false_delivery", g, broken)
	broken = g.snapshot()
	broken.air.models[0].recovered_kg = 200
	broken.air.models[0].delivered_kg -= 200
	reject("false_rescue", g, broken)
	broken = g.snapshot()
	broken.air.models[0].design.dry_kg += 100
	broken.air.models[0].mass_kg += 100
	reject("false_airframe", g, broken)
	broken = g.snapshot()
	broken.air.epochs[0] += 5.0
	broken.air.models[0].tick -= 5 * g.air.Aircraft.HZ
	broken.air.models[0].elapsed_s -= 5.0
	reject("false_commission", g, broken)
	check("return", g.aircraft[0].command("return"), true)
	g.advance(220.0)
	check("back", g.air_port(0), "cairn")
	var cairn: int = g.exchange.port_mass_g("cairn")
	check("refill", g.trade("refill", [tag, "filters", 100000]).ok, true)
	check("stock_used", g.exchange.port_mass_g("cairn"), cairn - 100000)
	check("refill_mass", g.aircraft[0].state.payload_kg, 100.0)
	check("refill_save", g.restore(disk(g.snapshot())), true)
	check("unload", g.trade("unload", [tag, 100000]).ok, true)
	check("back_to_start", g.exchange.port_mass_g("cairn"), cairn)
	check("final_save", g.restore(disk(g.snapshot())), true)
	var reserve: Dictionary = g.trade("reserve", ["cairn", "shoal", "filters", 57001, 2, -1, true])
	check("reserved", reserve.ok, true)
	check("load_reserved", g.trade("load", [reserve.id, tag]).ok, true)
	check("reserved_save", g.restore(disk(g.snapshot())), true)
	check("free_reserved", g.trade("cancel", [reserve.id]).ok, true)
	check("free_unload", g.trade("unload", [tag, 0]).ok, true)
	check("odd_grams", g.restore(disk(g.snapshot())), true)
	print("DONE ", count)
	quit(1 if failed else 0)

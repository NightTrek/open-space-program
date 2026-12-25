extends SceneTree
## LOG-02. Real vehicles and trade ledger. No replacement clocks or payment mocks.
const Schedule = preload("res://core/service/schedule.gd")
const Fleet = preload("res://core/program/fleet.gd")
const Yard = preload("res://core/yard/yard.gd")
const Exchange = preload("res://core/trade/exchange.gd")
const Wire = preload("res://core/storage/wire.gd")
const DAY := 86400
var count := 0
var failures := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = absf(actual - expected) <= tolerance if tolerance > 0 else actual == expected
	if not ok:
		failures += 1
	count += 1
	print("CASE ", JSON.stringify({"id": "SERVICE." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func disk(data: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(data, "", true, true))


func setup(n := 1, empty := true, limit_g := -1) -> Fleet:
	var w := Fleet.new()
	if limit_g >= 0:
		var config := Exchange.defaults()
		if w.has_method("create_plane"):
			config = w.air.add_ports(config)
		config.ports.loom.capacity_g.filters = limit_g
		w.exchange.configure(config)
	for i in n:
		var plan := Yard.default_design()
		if empty:
			plan.cargo_id = "empty"
			plan.payload_kg = Yard.POD_KG
		w.add(plan)
	return w


func terms(tag := "flight-1", destination := "loom", grams := 200000) -> Dictionary:
	return {"name": "North run", "tag": tag, "origin": "cairn", "destination": destination,
		"cargo_id": "filters", "grams": grams, "price_mcr_g": 3, "first_s": 120,
		"period_s": DAY, "lead_s": 120, "window_s": 60, "deadline_s": 3600,
		"turnaround_s": 60, "report_s": 30, "partial": false, "delegate": false}


func balanced(prefix: String, w) -> void:
	var totals: Dictionary = w.exchange.totals()
	check(prefix + ".mass", totals.inventory_g + totals.lost_g, totals.introduced_g)
	check(prefix + ".money", totals.cash_mcr + totals.escrow_mcr, totals.initial_cash_mcr)


func _initialize() -> void:
	lossless()
	reservations()
	competition()
	handover()
	calendar()
	open_window()
	orbital()
	month()
	validate()
	if Fleet.new().has_method("fit_lander"):
		remote("skein")
		remote("orra")
	if Fleet.new().has_method("create_plane"):
		islands()
	print("DONE ", count)
	quit(1 if failures else 0)


func lossless() -> void:
	var tiny := "0100000000000000".hex_decode().decode_double(0)
	var negative_zero := "0000000000000080".hex_decode().decode_double(0)
	var edge := {"integer": [-9223372036854775807 - 1, 0, 9223372036854775807, 9007199254740993],
		"real": [tiny, negative_zero, 0.0, 112.709547796770252148, 1.7976931348623157e308],
		"text": ["~d0000000000000080", "~~", "~", "~i3", "@credit", "あ", "", null, true],
		"$osp_wire": "vela-exact/1", "payload": {"~": "first"}}
	var wire = Wire.encode(edge)
	var saved = Wire.decode(disk(wire))
	check("wire.roundtrip", saved == edge, true)
	check("wire.exact_integer", typeof(saved.integer[0]), TYPE_INT)
	var scalar := PackedByteArray()
	scalar.resize(8)
	scalar.encode_double(0, saved.real[1])
	check("wire.negative_zero", scalar.hex_encode(), "0000000000000080")
	scalar.encode_double(0, saved.real[0])
	check("wire.denormal_bits", scalar.hex_encode(), "0100000000000000")
	check("wire.denormal", saved.real[0] > 0.0, true)
	check("wire.deterministic", JSON.stringify(Wire.encode(saved)) == JSON.stringify(wire), true)
	check("wire.legacy", Wire.decode({"schema": "vela-fleet/1", "name": "~i7"}).name, "~i7")
	check("wire.array", Wire.decode(disk(Wire.encode(["~x", 1.5, 2]))) == ["~x", 1.5, 2], true)
	check("wire.reject_inf", Wire.encode([INF]) == null, true)
	check("wire.reject_nan", Wire.encode({"n": NAN}) == null, true)
	check("wire.reject_node", Wire.encode(self) == null, true)
	check("wire.reject_key", Wire.encode({23: 2}) == null, true)
	var loop := []
	loop.append(loop)
	check("wire.cycle", Wire.encode(loop) == null, true)
	loop.clear()
	var failures_to_try := ["~i", "~i+12", "~i-0", "~i9223372036854775808", "~i-9223372036854775809",
		"~d000000000000f07f", "~d000000000000f87f", "~d00000000000000ffx", "~d-000000000000000",
		"~dZZZZZZZZZZZZZZZZ", "~x123", "~", 1.0, {"invalid": INF},
		"~i99999999999999999999", "~i-99999999999999999999", "~i+9223372036854775808"]
	for i in failures_to_try.size():
		var corrupt := wire.duplicate(true) as Dictionary
		corrupt.payload = [failures_to_try[i]]
		check("wire.bad.%d" % i, Wire.decode(corrupt) == null, true)
	for field in ["missing", "unknown", "extra"]:
		var corrupt := wire.duplicate(true) as Dictionary
		match field:
			"missing": corrupt.erase("payload")
			"unknown": corrupt["$osp_wire"] = "vela-exact/5"
			"extra": corrupt.future = true
		check("wire.reject." + field, Wire.decode(corrupt) == null, true)
	var live := setup()
	live.command("launch")
	live.advance(31.2345)
	var clone := Fleet.new()
	var bytes := JSON.stringify(Wire.encode(live.snapshot()), "", true, true)
	check("wire.flight", clone.restore(Wire.decode(JSON.parse_string(bytes))), true)
	check("wire.instant", live.active().state == clone.active().state, true)
	live.advance(265.0)
	clone.advance(265.0)
	check("wire.trajectory", live.active().state == clone.active().state, true)


func reservations() -> void:
	var w := setup()
	var b := Schedule.new()
	var x := w.exchange
	var mass: float = w.active().state.mass_kg
	var on_shelf: int = x.port_mass_g("cairn")
	var funds: int = x.state.balance_mcr.loom
	check("new", b.command(w, "create", terms()), true)
	check("route", b.state.routes.size(), 1)
	check("next", b.next_epoch(w), 120.0)
	check("held", b.state.runs["trip-1"].status, "reserved")
	check("free", x.available_g("cairn", "filters"), 60000)
	check("still_at_origin", x.port_mass_g("cairn"), on_shelf)
	check("budget_debit", x.state.balance_mcr.loom, funds - 600000)
	check("paid_nothing", x.state.balance_mcr.carrier, 0)
	check("buyer_independent", x.state.balance_mcr.skein, 6000000)
	check("escrow", b.state.routes["line-1"].held_mcr, 600000)
	check("no_delegate", b.has_delegate(), false)
	check("uncrewed", b.can_coast(w), true)
	balanced("reserve", w)
	check("wait", b.advance(w, 119.5, w.advance), true)
	check("all_empty", x.cargo_g("flight-1"), 0)
	check("fraction", b.advance(w, 0.5, w.advance), true)
	check("mass_added", w.active().state.mass_kg, mass + 200.0)
	check("shelf_debit", x.port_mass_g("cairn"), on_shelf - 200000)
	check("real_load", x.cargo_g("flight-1"), 200000)
	check("still_parked", b.state.runs["trip-1"].status, "loaded")
	var snapshot := b.snapshot()
	var restored := Schedule.new()
	check("archive", restored.restore(disk(snapshot), w), true)
	check("sync", restored.sync(w), true)
	check("idempotent", restored.snapshot() == snapshot, true)
	check("advance_deadline", restored.advance(w, 60.0, w.advance), true)
	check("inclusive", restored.state.runs["trip-1"].status, "loaded")
	restored.advance(w, 1.0, w.advance)
	check("missed_departure", restored.state.runs["trip-1"].status, "missed")
	check("unreserved_aboard", x.free_cargo_g("flight-1"), 200000)
	check("nothing_in_orbit", x.port_mass_g("loom"), 0)
	check("refund", x.state.balance_mcr.loom, funds)
	check("refund_record", restored.state.routes["line-1"].refunded_mcr, 600000)
	check("no_duplicate", restored.command(w, "cancel", {"run": "trip-1"}), false)
	check("mass_retained", w.active().state.mass_kg, mass + 200.0)
	balanced("miss", w)


func competition() -> void:
	var w := setup(2)
	var b := Schedule.new()
	var x := w.exchange
	b.command(w, "create", terms())
	var second := terms("flight-2", "skein", 80000)
	b.command(w, "create", second)
	check("short", b.state.runs["trip-2"].issue, "stock")
	check("no_debit", x.state.balance_mcr.skein, 6000000)
	check("offer_reserved", x.available_g("cairn", "filters"), 60000)
	check("stop", b.command(w, "cancel", {"run": "trip-2"}), true)
	second.partial = true
	b.command(w, "create", second)
	check("partial_reservation", b.state.runs["trip-3"].grams, 60000)
	check("partial_held", b.state.routes["line-3"].held_mcr, 180000)
	check("two_buyers", x.totals().escrow_mcr, 780000)
	check("zero_remaining", x.available_g("cairn", "filters"), 0)
	check("pause", b.command(w, "pause", {"id": "line-1"}), true)
	check("pause_keep", x.totals().escrow_mcr, 780000)
	check("close", b.command(w, "close", {"id": "line-1"}), true)
	check("other_unchanged", x.totals().escrow_mcr, 180000)
	check("released", x.available_g("cairn", "filters"), 200000)
	var funds := terms("flight-1", "orra")
	funds.price_mcr_g = 40
	b.command(w, "create", funds)
	check("funds", b.state.runs["trip-4"].issue, "funds")
	var budget := terms("flight-1", "orra")
	budget.budget_mcr = 599999
	b.command(w, "create", budget)
	check("budget", b.state.runs["trip-5"].issue, "budget")
	check("funds_preserved", x.state.balance_mcr.orra, 6000000)
	check("proof", b.state.events.any(func(e): return e.detail == "stock"), true)
	balanced("competition", w)


func open_window() -> void:
	var w := setup()
	var b := Schedule.new()
	b.command(w, "create", terms())
	var entry: Dictionary = b.state.runs["trip-1"]
	check("edited", b.command(w, "edit", {"id": "line-1", "grams": 50000, "period_s": 9000}), true)
	check("contract_unchanged", entry.terms.grams, 200000)
	check("future_change", b.state.routes["line-1"].terms.grams, 50000)
	check("future_epoch", b.state.routes["line-1"].next_s, 9120)
	check("manual_launch", w.command("launch"), true)
	b.advance(w, 181, w.advance)
	check("no_late_load", w.exchange.cargo_g("flight-1"), 0)
	check("missed_origin", entry.status, "missed")
	check("no_spawn", w.exchange.available_g("cairn", "filters"), 260000)
	check("manual_launch_continues", w.active().state.altitude_m > 0, true)
	check("edit_pause", b.command(w, "pause", {"id": "line-1"}), true)
	b.advance(w, 50000, w.advance)
	check("future_paused", b.state.runs.size(), 1)
	check("resume", b.command(w, "resume", {"id": "line-1"}), true)
	check("skip_off_duty", b.state.runs.size(), 1)
	check("future_only", b.state.routes["line-1"].next_s >= w.clock_s, true)
	balanced("open", w)


func orbital() -> void:
	var w := setup(1, false, 150000)
	var b := Schedule.new()
	var x := w.exchange
	var route := terms()
	route.first_s = 0
	route.partial = true
	route.deadline_s = DAY
	route.period_s = DAY * 2
	var shelf: int = x.port_mass_g("cairn")
	check("aboard", b.command(w, "create", route), true)
	var run: Dictionary = b.state.runs["trip-1"]
	check("no_duplicate_load", x.cargo_g("flight-1"), 200000)
	check("warehouse_unchanged", x.port_mass_g("cairn"), shelf)
	w.command("launch")
	b.advance(w, 500.0, w.advance)
	check("outbound", run.status, "outbound")
	check("no_early_payment", x.state.balance_mcr.carrier, 0)
	var meet := w.rendezvous()
	check("plan", meet.ok, true)
	if not meet.ok:
		return
	check("arm", w.schedule(meet.nodes), true)
	b.advance(w, meet.duration_s, w.advance)
	check("manual_port", w.begin_approach(), true)
	check("forecast_not_contact", x.state.balance_mcr.carrier, 0)
	b.advance(w, 600.0, w.advance)
	check("docked", w.port(0), "loom")
	check("holding_partial", run.status, "holding")
	check("sold", x.state.balance_mcr.carrier, 450000)
	check("held_balance", x.totals().escrow_mcr, 150000)
	check("partial_mass", x.cargo_g("flight-1"), 50000)
	check("partial_payload", w.active().state.design.payload_kg, Yard.POD_KG + 50.0)
	check("loom_mass", w.loom.state.mass_kg, 100150.0)
	check("contract_open", x.state.contracts[run.contract].status, "open")
	check("payment_record", b.state.routes["line-1"].paid_mcr, 450000)
	check("delivery_record", run.delivered_g, 150000)
	balanced("partial", w)
	var w2 := Fleet.new()
	var b2 := Schedule.new()
	check("world_reload", w2.restore(disk(w.snapshot())), true)
	check("table_reload", b2.restore(disk(b.snapshot()), w2), true)
	b2.advance(w2, DAY + 1 - w2.clock_s, w2.advance)
	check("expired", b2.state.runs["trip-1"].status, "expired")
	check("held_release", b2.state.routes["line-1"].held_mcr, 0)
	check("refund_remainder", b2.state.routes["line-1"].refunded_mcr, 150000)
	check("unsold_aboard", w2.exchange.free_cargo_g("flight-1"), 50000)
	check("no_double_payment", w2.exchange.state.balance_mcr.carrier, 450000)
	balanced("expired", w2)


func month() -> void:
	var a := setup(2)
	var a_book := Schedule.new()
	a.trade("produce", ["cairn", "filters", 2])
	a_book.command(a, "create", terms())
	var secondary := terms("flight-2", "skein", 150000)
	secondary.partial = true
	a_book.command(a, "create", secondary)
	var b := Fleet.new()
	var b_book := Schedule.new()
	check("copy_world", b.restore(disk(a.snapshot())), true)
	check("copy_table", b_book.restore(disk(a_book.snapshot()), b), true)
	check("month_jump", a_book.advance(a, 30 * DAY, a.advance), true)
	for elapsed in [70.25, 50.0, 40.75, 12 * DAY, 6 * DAY, 30 * DAY - 18 * DAY - 161]:
		b_book.advance(b, elapsed, b.advance)
		var fresh := Fleet.new()
		var fresh_table := Schedule.new()
		if not fresh.restore(disk(b.snapshot())) or not fresh_table.restore(disk(b_book.snapshot()), fresh):
			check("interrupted", false, true)
			return
		b = fresh
		b_book = fresh_table
	check("month", b.clock_s, 30.0 * DAY)
	check("competing", b_book.state.runs.size(), 62)
	check("missed_in_month", b_book.state.routes["line-1"].missed, 30)
	check("stock", b.exchange.state.lots == a.exchange.state.lots, true)
	check("jobs", b.exchange.state.jobs == a.exchange.state.jobs, true)
	check("payments", b.exchange.state.balance_mcr == a.exchange.state.balance_mcr, true)
	check("events", b_book.state.events == a_book.state.events, true)
	check("journal", b.exchange.snapshot() == a.exchange.snapshot(), true)
	check("manifest", b_book.snapshot() == a_book.snapshot(), true)
	check("first_mass", b.ships[0].state.mass_kg, a.ships[0].state.mass_kg)
	check("second_mass", b.ships[1].state.mass_kg, a.ships[1].state.mass_kg)
	balanced("month", b)


func validate() -> void:
	var w := setup()
	var b := Schedule.new()
	for key in ["name", "grams", "period_s", "destination", "report_s", "tag", "price_mcr_g", "delegate"]:
		var proposal := terms()
		proposal[key] = {"name": [], "grams": INF, "period_s": 0, "destination": "absent", "report_s": 0,
			"tag": "flight-0", "price_mcr_g": -5, "delegate": true}[key]
		check("reject." + key, b.command(w, "create", proposal), false)
	check("no_failed_insert", b.state.routes.is_empty(), true)
	b.command(w, "create", terms())
	var raw := disk(b.snapshot())
	for key in ["status", "epoch", "contract", "paid", "name", "schema", "pilot", "event", "ghost", "marker", "issued", "active", "forged", "altered"]:
		var corrupt := raw.duplicate(true)
		var s: Dictionary = corrupt.state
		match key:
			"status": s.runs["trip-1"].status = "delivered"
			"epoch": s.clock_s = "@420"
			"contract": s.runs["trip-1"].contract = "invalid"
			"paid": s.routes["line-1"].paid_mcr = "@600000"
			"name": s.routes["line-1"].terms.name = []
			"schema": corrupt.schema = "v999"
			"pilot": s.routes["line-1"].terms.delegate = true
			"event": s.events[0].seq = "@42"
			"ghost": s.routes.erase("line-1")
			"marker": s.events[0].kind = "unknown"
			"issued": s.events[-1].receipt = "bind/flight-1"
			"active": s.active.append("trip-1")
			"forged": s.runs["trip-1"].tag = "ghost"
			"altered": s.runs["trip-1"].due_s = "@-5"
		check("bad." + key, b.restore(corrupt, w), false)
		check("atomic." + key, b.snapshot() == raw, true)
	check("negative_time", b.advance(w, -10.0, w.advance), false)
	check("bad_clock", b.advance(w, INF, w.advance), false)
	check("no_step", b.advance(w, 1.0, Callable()), false)


func islands() -> void:
	var a := Fleet.new()
	var service := Schedule.new()
	check("island.new", a.create_plane("empty", "cairn", "shoal"), true)
	var route := terms("air-1", "shoal", 100000)
	route.period_s = 15 * DAY
	route.first_s = 60
	route.lead_s = 30
	route.delegate = true
	check("island.delegate", service.command(a, "create", route), true)
	check("island.cannot_coast", service.can_coast(a), false)
	check("island.before_departure", service.can_coast(a, 30.0), true)
	service.advance(a, 90, a.advance)
	check("island.airborne", a.aircraft[0].state.surface, "air")
	check("island.holds", a.exchange.totals().escrow_mcr, 300000)
	var b := Fleet.new()
	var interrupted := Schedule.new()
	check("island.reload_vehicle", b.restore(Wire.decode(disk(Wire.encode(a.snapshot())))), true)
	check("island.pose_at_restore", b.aircraft[0].state == a.aircraft[0].state, true)
	check("island.reload_crew", interrupted.restore(disk(service.snapshot()), b), true)
	check("island.month", service.advance(a, 30 * DAY - 90, a.advance), true)
	interrupted.advance(b, 600, b.advance)
	check("island.return", b.air_port(0), "cairn")
	check("island.one_payment", b.exchange.state.balance_mcr.carrier, 300000)
	check("island.fuel", b.aircraft[0].state.fuel_kg < 300.0, true)
	check("island.rest", interrupted.advance(b, 30 * DAY - 690, b.advance), true)
	check("island.two_flights", interrupted.state.routes["line-1"].delivered, 2)
	check("island.payment", b.exchange.state.balance_mcr.carrier, 600000)
	check("island.warehouse", b.exchange.available_g("cairn", "filters"), 60000)
	check("island.arrival_stock", b.exchange.port_mass_g("shoal"), 200000)
	check("island.physical_mass", b.aircraft[0].state.mass_kg, a.aircraft[0].state.mass_kg, 1e-8)
	check("island.position", b.aircraft[0].state.position_m == a.aircraft[0].state.position_m, true)
	check("island.history", interrupted.snapshot() == service.snapshot(), true)
	check("island.financing", b.exchange.snapshot() == a.exchange.snapshot(), true)
	balanced("island", b)
	var manual := Fleet.new()
	var orders := Schedule.new()
	manual.create_plane("empty", "cairn", "shoal")
	route.first_s = 0
	orders.command(manual, "create", route)
	check("island.owned", orders.has_delegate(), true)
	check("island.reclaim", orders.command(manual, "manual", {"id": "line-1"}), true)
	check("island.manual", manual.aircraft[0].state.mode, "manual")
	check("island.no_retake", orders.has_delegate(), false)
	check("island.still_loaded", manual.exchange.cargo_g("air-1"), 100000)
	balanced("manual", manual)
	var stick = Fleet.new()
	var delegated := Schedule.new()
	stick.create_plane("empty", "cairn", "shoal")
	delegated.command(stick, "create", route)
	stick.aircraft[0].command("throttle", 0.43)
	check("stick.sync", delegated.sync(stick), true)
	check("stick.manual", stick.aircraft[0].state.mode, "manual")
	check("stick.throttle", stick.aircraft[0].state.throttle, 0.43)
	check("stick.released", delegated.controller("air-1"), "")
	check("stick.owner", delegated.has_delegate(), false)
	check("stick.saved", delegated.restore(disk(delegated.snapshot()), stick), true)
	check("stick.same_pod", stick.exchange.cargo_g("air-1"), 100000)
	check("stick.no_teleport", stick.air_port(0), "cairn")


func handover() -> void:
	var w := setup(2)
	var book := Schedule.new()
	var x := w.exchange
	var route := terms()
	book.command(w, "create", route)
	var trip: Dictionary = book.state.runs["trip-1"]
	check("manual_change", w.trade("load", [trip.contract, "flight-2"]).ok, true)
	check("follow", book.sync(w), true)
	check("holder", trip.tag, "flight-2")
	check("other_empty", x.free_cargo_g("flight-1"), 0)
	check("carried", x.cargo_g("flight-2"), 200000)
	check("reassigned_saved", book.restore(disk(book.snapshot()), w), true)
	check("manual_cancel", w.trade("cancel", [trip.contract]).ok, true)
	book.sync(w)
	check("reconciled", book.state.runs["trip-1"].status, "cancelled")
	check("carrier_still_owns", x.free_cargo_g("flight-2"), 200000)
	check("zero_held", book.state.routes["line-1"].held_mcr, 0)
	balanced("manual_change", w)
	route.grams = 50000
	route.budget_mcr = 100000
	book.command(w, "create", route)
	check("waiting_budget", book.state.runs["trip-2"].issue, "budget")
	book.command(w, "edit", {"id": "line-2", "budget_mcr": 600000})
	book.sync(w)
	check("fund_waiting", book.state.runs["trip-2"].status, "reserved")
	check("budget_cleared", book.state.runs["trip-2"].issue, "")


func calendar() -> void:
	var w := setup()
	var b := Schedule.new()
	var r := terms()
	r.first_s = 1
	r.lead_s = 0
	r.period_s = 5
	r.window_s = 1
	b.command(w, "create", r)
	var all_ok := true
	for i in 180:
		if not b.advance(w, 1.0 / 60.0, w.advance):
			all_ok = false
	check("frame_sync", all_ok, true)
	check("frame_epoch", w.clock_s, 3.0, 1e-8)
	check("frame_miss", b.state.runs["trip-1"].status, "missed")
	w.advance(86400.0)
	b.sync(w)
	check("offline_misses", b.state.routes["line-1"].missed, 17281)
	check("offline_events", b.state.events[-1].kind, "skipped")
	check("offline_saved", b.restore(disk(b.snapshot()), w), true)
	check("offline_refund", w.exchange.totals().escrow_mcr, 0)
	balanced("calendar", w)


func remote(destination: String) -> void:
	var world = Fleet.new()
	var service := Schedule.new()
	check(destination + ".ship", world.add(world.Route.carrier()), true)
	if destination == "skein":
		check("skein.lander", world.fit_lander(600.0, 640.0), true)
	var route := terms("flight-1", destination)
	route.first_s = 0
	route.period_s = 1100 * DAY
	route.deadline_s = 1000 * DAY
	check(destination + ".schedule", service.command(world, "create", route), true)
	check(destination + ".escrow", world.exchange.totals().escrow_mcr, 600000)
	check(destination + ".launch", world.command("launch"), true)
	service.advance(world, 1500.0, world.advance)
	check(destination + ".plan", world.depart(destination), true)
	if not world.route().active():
		return
	service.advance(world, world.route().time_left() * 0.6, world.advance)
	check(destination + ".inflight", world.exchange.state.balance_mcr.carrier, 0)
	var restored = Fleet.new()
	check(destination + ".world", restored.restore(Wire.decode(disk(Wire.encode(world.snapshot())))), true)
	check(destination + ".reload", service.restore(disk(service.snapshot()), restored), true)
	service.advance(restored, restored.route().time_left(), restored.advance)
	if destination == "skein":
		check("skein.orbit", restored.exchange.state.balance_mcr.carrier, 0)
		check("skein.descend", restored.descend(true), true)
		service.advance(restored, restored.route().time_left(), restored.advance)
		check("skein.handoff", restored.exchange.state.balance_mcr.carrier, 0)
		service.advance(restored, 30, restored.advance)
		check("skein.landed", restored.trip().state.phase, "landed")
	check(destination + ".port", restored.port(0), destination)
	check(destination + ".paid", restored.exchange.state.balance_mcr.carrier, 600000)
	check(destination + ".empty", restored.exchange.cargo_g("flight-1"), 0)
	check(destination + ".store", restored.exchange.available_g(destination, "filters", destination), 200000)
	check(destination + ".closed", service.state.runs["trip-1"].status, "delivered")
	check(destination + ".next", service.state.routes["line-1"].next_s, 1100 * DAY)
	check(destination + ".restorable", Fleet.new().restore(Wire.decode(disk(Wire.encode(restored.snapshot())))), true)
	balanced(destination + ".delivered", restored)

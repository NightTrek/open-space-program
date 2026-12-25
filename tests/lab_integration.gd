extends SceneTree
# Full campaign journey through wind calibration, a landing and a sample return.
# Requires the host with expedition, network and research integrations.
const Fleet = preload("res://core/program/fleet.gd")
const Route = preload("res://core/routes/route.gd")
const Values = preload("res://core/storage/values.gd")
var count := 0
var failed := false


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "LAB_TRIP." + id, "ok": ok, "actual": actual, "expected": expected}))


func disk(state: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(state, "", true, true))


func reload(id: String, f) -> bool:
	var original: Dictionary = f.snapshot()
	var lab: Dictionary = disk(f.research.snapshot())
	var candidate = Fleet.new()
	var valid: bool = candidate.restore(disk(original))
	check(id + ".read", valid, true)
	if not valid:
		return false
	check(id + ".clock", absf(candidate.clock_s - f.clock_s) < 1e-6, true)
	check(id + ".mass", absf(candidate.active().state.mass_kg - f.active().state.mass_kg) < 1e-6, true)
	check(id + ".cash", candidate.exchange.state.balance_mcr, f.exchange.state.balance_mcr)
	check(id + ".stock", candidate.exchange.cargo_g(f.pod_tag(0)), f.exchange.cargo_g(f.pod_tag(0)))
	check(id + ".location", candidate.port(0), f.port(0))
	check(id + ".phase", candidate.route().state.phase, f.route().state.phase)
	var result: bool = f.restore(disk(candidate.snapshot()))
	check(id + ".lab", Values.same(lab, f.research.snapshot()), true)
	return result


func _initialize() -> void:
	var g := Fleet.new()
	check("career.open", g.fund("start", [2000000]).ok, true)
	check("career.reserve", g.fund("order", [g.draft]).ok, true)
	g.advance(450.0)
	check("career.paid_once", g.fund("collect", ["build/1"]).ok, true)
	check("career.ship", g.campaign.state.assets.size(), 1)
	check("career.snapshot", Fleet.new().restore(disk(g.snapshot())), true)
	var f = Fleet.new()
	check("career.start", f.fund("start", [4000000]).ok, true)
	if not f.has_method("study") or not f.has_method("depart"):
		check("requires_campaign_host", false, true)
		quit(1)
		return
	skein(f)
	print("DONE ", count)
	quit(1 if failed else 0)


func skein(f) -> void:
	check("new", f.add(Route.carrier()), true)
	var tag: String = f.pod_tag(0)
	var empty: float = f.active().state.mass_kg
	check("fit", f.fit_lander(600.0, 640.0), true)
	check("full", f.active().state.mass_kg, empty + 1240.0)
	check("too_soon", f.depart("skein"), false)
	check("unload", f.trade("unload", [tag, 100000]).ok, true)
	check("landermass", f.active().state.mass_kg, empty + 1140.0)
	check("reload", f.trade("refill", [tag, "filters", 100000]).ok, true)
	var sale: Dictionary = f.trade("accept", [tag, "skein", 3, -1, true, 0])
	check("book", sale.ok, true)
	if not sale.ok or not reload("deck", f): return
	for topic in ["orbit", "home", "skein"]:
		check("accepted." + topic, f.fund("book", [topic, 0, -1.0]).ok, true)
	check("record1", f.study("record", ["wind"]).ok, true)
	f.advance(60.0)
	check("record2", f.study("record", ["wind"]).ok, true)
	f.advance(60.0)
	f.study("curate_all", [])
	check("forecast", f.study("publish", ["forecast"]).ok, true)
	f.advance(f.research.inspect(f).lull.wait_s)
	check("up", f.command("launch"), true)
	f.advance(1.0)
	check("record3", f.study("record", ["wind"]).ok, true)
	f.advance(60.0)
	f.study("curate_all", [])
	check("trial", f.study("publish", ["trial"]).ok, true)
	f.advance(1500.0)
	check("phase", f.active().state.phase, "orbit")
	check("depart", f.depart("skein"), true)
	if not f.route().active(): return
	check("no_pair", f.begin_approach(), false)
	check("in_transfer", f.command("return"), false)
	f.advance(f.route().time_left() * 0.6)
	if not reload("crossing", f): return
	f.advance(f.route().time_left())
	check("park", f.route().state.body, "skein")
	check("no_surface_receipt", f.trade("deliver", [sale.id, 0]).ok, false)
	check("detach", f.descend(true), true)
	if f.route().state.phase != "descent": return
	check("detached", absf(f.active().state.design.payload_kg - 700.0) < 0.00001, true)
	f.advance(113.12)
	if not reload("powered", f): return
	f.advance(f.route().time_left())
	check("local", f.route().state.phase, "surface")
	if not f.trip(): return
	check("handoff", f.trip().state.y, 90.0)
	check("no_airdrop", f.port(0), "")
	f.advance(30.0)
	check("rest", f.trip().state.phase, "landed")
	check("settlement", f.port(0), "skein")
	var carried: float = f.trip().mass_kg()
	var carrier: float = f.active().state.mass_kg
	check("part", f.trade("deliver", [sale.id, 150000]).ok, true)
	check("lighter", absf(f.trip().mass_kg() - carried + 150.0) < 1e-6, true)
	check("parked_same", f.active().state.mass_kg, carrier)
	check("first_payment", f.exchange.state.balance_mcr.carrier, 450000)
	if not reload("depot", f): return
	check("settle", f.trade("deliver", [sale.id, 0]).ok, true)
	check("cash", f.exchange.state.balance_mcr.carrier, 600000)
	check("no_repeat", f.trade("deliver", [sale.id, 0]).ok, false)
	check("eva", f.trip().command("eva"), true)
	check("survey", f.trip().command("survey"), true)
	f.receive_surveys()
	check("field.body", f.network.state.observations["field/1"].body, "skein")
	check("field.visible", f.research.inspect(f).shelf.has("field/1"), true)
	check("beacon", f.trip().command("beacon"), true)
	check("collect", f.trip().command("sample"), true)
	f.advance(60.0)
	check("sample", f.trip().state.sample_kg > 0, true)
	if not reload("field", f): return
	check("board", f.trip().command("board"), true)
	f.advance(60.0)
	check("stowed", f.trip().state.stowed_kg > 0.0, true)
	check("ascent", f.trip().command("ascend"), true)
	f.update_port(f.selected)
	var manual = Fleet.new()
	check("manual_start", manual.restore(disk(f.snapshot())), true)
	check("manual_burn", manual.trip().command("throttle", 1.0), true)
	manual.advance(86400.0)
	check("manual_recovery", manual.trip().state.phase, "landed")
	check("manual_sample", manual.trip().state.stowed_kg, 0.8)
	check("manual_depot", manual.port(0), "skein")
	check("manual_resume", Fleet.new().restore(disk(manual.snapshot())), true)
	var background = Fleet.new()
	check("background_liftoff", background.restore(disk(f.snapshot())), true)
	var elapsed: float = f.trip().advance(30.0)
	check("stop_at_handoff", elapsed > 0.0 and elapsed < 30.0, true)
	f.advance(elapsed, f.selected)
	check("departed", f.trip().state.phase, "departed")
	var deferred = Fleet.new()
	check("pending_restored", deferred.restore(disk(f.snapshot())), true)
	background.advance(86400.0)
	deferred.advance(86400.0 - elapsed)
	check("no_frozen_lander", deferred.trip() == null and background.trip() == null, true)
	check("background_ascent", background.route().state.phase, "parking")
	check("after_resume", deferred.route().state.phase, "parking")
	check("background_ownership", deferred.sorties[0].sample_kg(), 0.8)
	check("match_fuel", absf(background.route().state.lander.fuel_kg - deferred.route().state.lander.fuel_kg) < 1e-8, true)
	check("match_clock", absf(background.clock_s - deferred.clock_s) < 1e-8, true)
	check("matched_save", Fleet.new().restore(disk(background.snapshot())), true)
	check("return_leg", f.ascend(), true)
	if f.route().state.phase != "ascent": return
	check("sample_log", f.site.taken.size(), 1)
	check("history", f.site.surveys.size(), 1)
	check("beacon_saved", f.site.beacons.size(), 1)
	f.advance(100.0)
	if not reload("climb", f): return
	f.advance(f.route().time_left())
	check("joined", f.route().state.phase, "parking")
	check("real_mass", absf(f.active().state.design.payload_kg - 700.0 - f.route().lander_kg()) < 1e-6, true)
	check("parked.proof", f.study("curate", ["core/flight-1/lace"]).ok, false)
	check("return", f.depart("vela"), true)
	f.advance(f.route().time_left())
	check("local_control", f.route().active(), false)
	check("reentry", f.command("return"), true)
	f.advance(4000.0)
	check("home", f.active().state.phase, "landed")
	check("core.landed", f.research.inspect(f).shelf["core/flight-1/lace"].available, true)
	check("field.status", f.network.state.observations["field/1"].status, "received")
	f.study("curate_all", [])
	for topic in ["terrain","orbit","core","atlas"]:
		check("lab." + topic, f.study("publish", [topic]).ok, true)
	check("no_cash_loss", f.exchange.state.balance_mcr.carrier, 600000)
	if not reload("history", f): return
	check("earned", f.campaign.state.earned_mcr, 2960000)
	check("fund_inspect", f.fund("inspect", [0]).ok, true)
	check("after_inspection", Fleet.new().restore(disk(f.snapshot())), true)
	check("saved_cores", f.site.taken.size(), 1)
	check("clock_market", f.exchange.state.clock_s, floori(f.clock_s))
	check("clock_lab", absf(f.loom.state.elapsed_s - f.clock_s) < f.Vehicle.DT, true)

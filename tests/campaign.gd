extends SceneTree

const Fleet = preload("res://core/program/fleet.gd")
const Ledger = preload("res://core/campaign/campaign.gd")
const Yard = Fleet.Yard


class Cooperative:
	var fleet := Fleet.new()
	var campaign := Ledger.new()

	func _get(property: StringName) -> Variant:
		return fleet.get(property)

	func fund(kind: String, args: Array) -> Dictionary:
		return campaign.submit(self, kind, args)

	func advance_service(seconds: float) -> void:
		fleet.advance(seconds)
		campaign.sync(self)

	func add(design: Dictionary) -> bool:
		var ok := fleet.add(design)
		campaign.sync(self)
		return ok

	func command(action: String, value := 0.0) -> bool:
		var ok := fleet.command(action, value)
		campaign.sync(self)
		return ok

	func restored() -> bool:
		var next := Fleet.new()
		var account := Ledger.new()
		var sim: Variant = JSON.parse_string(JSON.stringify(fleet.snapshot(), "", true, true))
		var money: Variant = JSON.parse_string(JSON.stringify(campaign.snapshot(), "", true, true))
		if not next.restore(sim) or not account.restore(money, next):
			return false
		fleet = next
		campaign = account
		return true


var failed := false
var count := 0


func check(name: String, actual: Variant, expected: Variant) -> void:
	count += 1
	var ok: bool = actual == expected
	failed = failed or not ok
	print("CASE ", JSON.stringify({"id": "CAMPAIGN." + name, "actual": actual, "expected": expected,
		"ok": ok, "tolerance": 0.0}))


func _reconcile(f: Cooperative, id: String) -> void:
	var account := f.campaign.state
	var cash: int = account.capital_mcr + account.earned_mcr + account.debt_mcr + account.rebates_mcr \
		- account.spent_mcr - account.committed_mcr
	check(id + ".cash", account.cash_mcr, cash)
	var holds := 0
	for job in account.jobs.values():
		if job.status == "open":
			holds += int(job.award_mcr)
	check(id + ".escrow", account.escrow_mcr, holds)
	var builds := 0
	for order in account.orders.values():
		if order.status in ["building", "ready"]:
			builds += int(order.cost_mcr)
	check(id + ".procurement", account.committed_mcr, builds)
	var ledger := 0
	var balanced := true
	for item in account.journal:
		ledger += int(item.change_mcr)
		balanced = balanced and ledger == item.after_mcr
	check(id + ".timeline", balanced and ledger == cash, true)


func _restore(f: Cooperative, id: String) -> void:
	var original := f.campaign.snapshot()
	check(id + ".read", f.restored(), true)
	check(id + ".stable", Ledger.Terms.same(f.campaign.snapshot(), original), true)
	var host := {"clock_s": f.fleet.clock_s, "plans": f.fleet.plans, "ships": f.fleet.ships,
		"sorties": f.fleet.sorties, "exchange": f.fleet.exchange, "logbook": f.fleet.logbook}
	check(id + ".host_candidate", Ledger.new().restore(f.campaign.snapshot(), host), true)
	_reconcile(f, id)


func _reject(f: Cooperative, edited: Variant, id: String) -> void:
	var original := f.campaign.snapshot()
	check(id + ".reject", f.campaign.restore(edited, f.fleet), false)
	check(id + ".preserve", Ledger.Terms.same(f.campaign.snapshot(), original), true)


func _kestrel(budget := 2500000) -> Cooperative:
	var f := Cooperative.new()
	f.fund("start", [budget])
	f.add(Yard.default_design())
	return f


func _flight() -> void:
	var f := Cooperative.new()
	check("sandbox", f.campaign.state.started, false)
	check("start", f.fund("start", [2500000]).ok, true)
	check("build", f.add(Yard.default_design()), true)
	check("invoiced", f.campaign.state.cash_mcr, 1618400)
	var booked := f.fund("book", ["orbit", 0, 1000.0])
	check("book", booked.ok, true)
	check("duplicate", f.fund("book", ["orbit", 0, 1000.0]).duplicate, true)
	check("home", f.fund("book", ["home", 0, -1.0]).ok, true)
	check("escrow", f.campaign.state.escrow_mcr, 1160000)
	check("not_cash", f.campaign.state.cash_mcr, 1618400)
	check("launch", f.command("launch"), true)
	f.advance_service(100.0)
	_restore(f, "ascent")
	f.advance_service(400)
	var bill: Dictionary = f.campaign.state.jobs[booked.id]
	check("paid", bill.status, "paid")
	check("earned", f.campaign.state.earned_mcr, 920000)
	check("escrow_left", f.campaign.state.escrow_mcr, 240000)
	check("trace", f.fleet.logbook[bill.evidence.seq].event, "Orbit")
	check("receipt", bill.settlement, "close/service/1")
	check("late_cancel", f.fund("cancel", [booked.id]).ok, false)
	check("no_recovery_in_orbit", f.fund("inspect", [0]).ok, false)
	_restore(f, "paid")
	var after := f.campaign.snapshot()
	for i in 10:
		f.campaign.sync(f)
	check("no_double_award", Ledger.Terms.same(f.campaign.snapshot(), after), true)
	var before_mcr: int = f.campaign.state.cash_mcr
	var repeated := f.fund("book", ["orbit", 0, -1.0])
	check("second_needs_new_evidence", f.campaign.state.jobs[repeated.id].status, "open")
	check("deorbit", f.command("return"), true)
	f.advance_service(4000.0)
	check("landed", f.fleet.active().state.phase, "landed")
	check("return.paid", f.campaign.state.jobs["service/2"].status, "paid")
	check("return.failed", f.campaign.state.jobs[repeated.id].status, "failed")
	check("return.escrow", f.campaign.state.escrow_mcr, 0)
	check("return.balance", f.campaign.state.cash_mcr, before_mcr + 240000)
	var physical: Dictionary = f.fleet.snapshot()
	var value: int = f.campaign.inspect(f).inspection.rebate_mcr
	check("rebate.net", value > 0 and value < 56000, true)
	check("rebate.inspect", f.fund("inspect", [0]).ok, true)
	check("rebate.earned", f.campaign.state.rebates_mcr, value)
	check("rebate.unchanged", f.fleet.snapshot() == physical, true)
	check("rebate.repeat", f.fund("inspect", [0]).duplicate, true)
	_restore(f, "landed")
	check("rebate.repeat_disk", f.fund("inspect", [0]).duplicate, true)
	var valid := f.campaign.snapshot()
	var bad := valid.duplicate(true)
	bad.ledger.back().after_mcr = "@5"
	_reject(f, bad, "balance")
	bad = valid.duplicate(true)
	bad.ledger.append(bad.ledger.back())
	_reject(f, bad, "second_rebate")
	bad = valid.duplicate(true)
	bad.steps.append(bad.steps.back())
	_reject(f, bad, "duplicate_step")
	bad = valid.duplicate(true)
	bad.steps.back().revision = "@9000"
	_reject(f, bad, "future_revision")
	bad = valid.duplicate(true)
	bad.steps.back().epoch_s = f.fleet.clock_s + 0.1
	_reject(f, bad, "future_clock")
	bad = valid.duplicate(true)
	bad.steps[0].log_count = "@-1"
	_reject(f, bad, "bad_cursor")
	bad = valid.duplicate(true)
	bad.steps[0].args[0] = "@2500001"
	_reject(f, bad, "capital_change")
	bad = valid.duplicate(true)
	bad.steps[0].args = 1
	_reject(f, bad, "bad_args")
	bad = valid.duplicate(true)
	bad.steps[2].kind = "reward"
	_reject(f, bad, "unknown")
	f.fleet.logbook[bill.evidence.seq].event = "Orbit planned"
	_reject(f, valid, "lost_proof")
	f.fleet.logbook[bill.evidence.seq].event = "Orbit"
	var landed: float = f.fleet.ships[0].state.impact_mps
	f.fleet.ships[0].state.impact_mps += 1.0
	_reject(f, valid, "inspection_source")
	f.fleet.ships[0].state.impact_mps = landed
	check("restore_after_bad", f.campaign.restore(valid, f.fleet), true)


func _deadlines() -> void:
	var pilot := _kestrel()
	pilot.command("launch")
	pilot.advance_service(500)
	var orbit_s: float = pilot.fleet.logbook.filter(func(row): return row.event == "Orbit")[0].time
	for entry in [[0.0, "paid"], [-Fleet.Vehicle.DT, "expired"], [Fleet.Vehicle.DT, "paid"]]:
		var f := _kestrel()
		var end: float = orbit_s + entry[0]
		var id := "deadline.exact" if entry[0] == 0.0 else ("deadline.early" if entry[0] < 0.0 else "deadline.late")
		var job := f.fund("book", ["orbit", 0, end])
		# Compare the same completed launch against three alternative terms.
		# Each branch replays the full flight and exchange checkpoint.
		check(id + ".flight", f.fleet.restore(pilot.fleet.snapshot()), true)
		check(id + ".sync", f.campaign.sync(f), true)
		check(id + ".result", f.campaign.state.jobs[job.id].status, entry[1])
		check(id + ".revenue", f.campaign.state.earned_mcr, 920000 if entry[1] == "paid" else 0)
		_restore(f, id)
	var f := _kestrel()
	var sale := f.fund("book", ["orbit", 0, 60.0])
	f.advance_service(60.0)
	check("at_cutoff", f.campaign.state.jobs[sale.id].status, "open")
	f.advance_service(0.125)
	check("after_cutoff", f.campaign.state.jobs[sale.id].status, "expired")
	check("after_cash", f.campaign.state.cash_mcr, 1618400)
	check("past_cutoff", f.fund("book", ["orbit", 0, 60.0]).ok, false)
	var cancel := f.fund("book", ["orbit", 0, -1.0])
	check("cancel", f.fund("cancel", [cancel.id]).ok, true)
	check("cancel_twice", f.fund("cancel", [cancel.id]).ok, false)
	f.command("launch")
	f.advance_service(500.0)
	check("no_revival", f.campaign.state.earned_mcr, 0)
	_restore(f, "missed")


func _loss() -> void:
	var f := _kestrel(1000)
	var id: String = f.fund("book", ["orbit", 0, -1.0]).id
	check("loss.shortfall", f.campaign.state.cash_mcr, -880600)
	check("loss.allowed", f.command("throttle", 1.0), true)
	f.advance_service(10.0)
	f.command("coast")
	f.advance_service(100.0)
	check("loss.crashed", f.fleet.active().state.phase, "crashed")
	check("loss.status", f.campaign.state.jobs[id].status, "failed")
	check("loss.cash", f.campaign.state.cash_mcr, -880600)
	check("loss.refund", f.campaign.state.escrow_mcr, 0)
	check("loss.inspect", f.fund("inspect", [0]).ok, false)
	check("loss.loan", f.fund("loan", [2000000]).ok, true)
	check("loss.debt", f.campaign.state.debt_mcr, 2000000)
	check("loss.cash_short", f.fund("repay", [2000000]).ok, false)
	check("loss.repay", f.fund("repay", [110000]).ok, true)
	check("loss.excess", f.fund("repay", [1900000]).ok, false)
	_restore(f, "credit")
	check("loss.next", f.add(Yard.default_design()), true)
	var fresh := f.fund("book", ["orbit", 1, -1])
	f.command("launch")
	f.advance_service(500.0)
	check("loss.recovery", f.campaign.state.jobs[fresh.id].status, "paid")
	check("loss.no_reassignment", f.campaign.state.jobs[id].status, "failed")
	check("loss.ships", f.fleet.ships.size(), 2)
	_restore(f, "recovery")


func _procurement() -> void:
	var f := Cooperative.new()
	var d := Yard.default_design()
	var quote := Ledger.Terms.quote(d)
	check("price.hull", quote.hull_mcr, 140000)
	check("price.engine", quote.engine_mcr, 266400)
	check("price.tank", quote.tank_mcr, 139200)
	check("price.propellant", quote.fuel_mcr, 128500)
	check("price.cargo", quote.supplies_mcr, 50000)
	check("price.standard", quote.standard_mcr, 724100)
	check("price.instant", quote.instant_mcr, 881600)
	check("price.lead", quote.lead_s, 450.0)
	check("price.blank", Ledger.Terms.quote(Yard.preset(2)), {})
	f.fund("start", [3000000])
	var first := f.fund("order", [d])
	var second := f.fund("order", [d])
	var third := f.fund("order", [Yard.preset(1)])
	check("order.created", first.ok and second.ok and third.ok, true)
	check("order.count", f.fleet.ships.size(), 0)
	check("order.premature", f.fund("collect", [first.id]).ok, false)
	d.name = "Revised"
	check("order.snapshot", f.campaign.state.orders[first.id].design.name, "Kestrel")
	f.advance_service(250.0)
	check("order.cancel", f.fund("cancel_order", [third.id]).ok, true)
	check("order.double_cancel", f.fund("cancel_order", [third.id]).ok, false)
	check("order.refund", f.campaign.state.committed_mcr, 1448200)
	check("order.refund_cash", f.campaign.state.cash_mcr, 1551800)
	_restore(f, "building")
	f.advance_service(200)
	check("order.exact", f.campaign.state.orders[first.id].status, "ready")
	check("order.manual", f.fund("enrollment", [false]).ok, true)
	check("order.independent", f.add(Yard.default_design()), true)
	check("order.no_bill", f.campaign.state.assets.size(), 0)
	check("order.pick_second", f.fund("collect", [second.id]).ok, true)
	check("order.same_cash", f.campaign.state.cash_mcr, 1551800)
	check("order.remaining", f.campaign.state.committed_mcr, 724100)
	check("order.spent", f.campaign.state.spent_mcr, 724100)
	check("order.no_clone", f.fund("collect", [second.id]).ok, false)
	check("order.cannot_cancel", f.fund("cancel_order", [second.id]).ok, false)
	check("order.reference", f.campaign.state.orders[second.id].ship, "flight-2")
	_restore(f, "collected")
	check("order.resume", f.fund("enrollment", [true]).ok, true)
	check("order.auto", f.add(Yard.default_design()), true)
	check("order.matched", f.campaign.state.orders[first.id].ship, "flight-3")
	check("order.debit_once", f.campaign.state.cash_mcr, 1551800)
	check("order.non_member", f.fund("book", ["orbit", 0, -1.0]).ok, false)
	check("order.no_bill_before_adopt", f.campaign.state.assets.size(), 2)
	check("order.adopt", f.fund("adopt", [0]).ok, true)
	check("order.already_adopted", f.fund("adopt", [0]).duplicate, true)
	check("order.charge", f.campaign.state.cash_mcr, 670200)
	_restore(f, "adopted")
	var altered := f.campaign.inspect(f)
	altered.orders[first.id].design.name = "edited"
	altered.journal.clear()
	check("view.isolated", f.campaign.state.orders[first.id].design.name, "Kestrel")
	check("view.journal", not f.campaign.state.journal.is_empty(), true)


func _legacy() -> void:
	var f := Cooperative.new()
	f.add(Yard.default_design())
	f.fleet.fit_lander()
	f.advance_service(1.0)
	check("legacy.quiet", f.campaign.state.journal, [])
	check("legacy.not_open", f.fund("loan", [1000]).ok, false)
	_restore(f, "legacy")
	check("legacy.start", f.fund("start", [0]).ok, true)
	check("legacy.reopen", f.fund("start", [99999999]).ok, false)
	check("legacy.independent", f.campaign.state.assets, {})
	check("legacy.no_free_loaner", f.fund("book", ["home", 0, -1.0]).ok, false)
	check("legacy.adopt_cost", f.campaign.inspect(f).enroll_mcr, 968800)
	check("legacy.adopt", f.fund("adopt", [0]).ok, true)
	check("legacy.bill", f.campaign.state.spent_mcr, 968800)
	_restore(f, "adopt_lander")
	for pair in [["book", ["unknown", 0, -1]], ["order", [Yard.preset(2)]], ["adopt", [1]],
			["enrollment", [1]], ["inspect", [0, 0.0]], ["loan", [-1]], ["repay", [0]],
			["collect", [1]], ["start", []], ["cancel", [null]], ["close", []]]:
		check("invalid." + pair[0], f.fund(pair[0], pair[1]).ok, false)
	check("invalid.time", f.fund("book", ["orbit", 0, NAN]).ok, false)
	check("invalid.ship", f.fund("book", ["orbit", -1, -1]).ok, false)
	_reject(f, false, "invalid_archive")
	_reject(f, {"schema": Ledger.SCHEMA, "steps": [], "ledger": 1}, "invalid_ledger")
	_reject(f, {"schema": Ledger.SCHEMA, "steps": [null], "ledger": []}, "invalid_steps")
	_reject(f, {"schema": "unknown", "steps": [], "ledger": []}, "invalid_version")


func _numbers() -> void:
	var f := Cooperative.new()
	var exact := 9007199254740993
	check("large.start", f.fund("start", [exact]).ok, true)
	_restore(f, "large")
	check("large.exact", f.campaign.state.cash_mcr, exact)
	check("large.maximum", f.fund("loan", [Ledger.Terms.MAX - exact]).ok, true)
	check("large.overflow", f.fund("loan", [1]).ok, false)
	check("large.at_limit", f.campaign.state.cash_mcr, Ledger.Terms.MAX)
	_restore(f, "large_max")
	check("large.credits", Ledger.Terms.credits(exact), "9007199254740.993")
	check("large.parse", Ledger.Terms.parse_credits("9007199254740.993"), exact)
	check("large.limit", Ledger.Terms.parse_credits("9223372036854775.807"), Ledger.Terms.MAX)
	check("large.reject", Ledger.Terms.parse_credits("9223372036854775.808"), -1)
	check("fraction", Ledger.Terms.parse_credits("1.2"), 1200)
	check("fraction.nosplit", Ledger.Terms.parse_credits("0.1001"), -1)
	check("fraction.negative", Ledger.Terms.parse_credits("-1"), -1)


func _fractional_orders() -> void:
	# These issue epochs exposed a one-unit rounding change when rebuilding
	# the agreed completion from the issue time and lead time after JSON.
	for i in [40, 41, 67, 73]:
		var id := "fractional.%d" % i
		var f := Cooperative.new()
		f.advance_service(i * 0.00123456789 + i * i * 0.36)
		f.fund("start", [1000000])
		f.fund("order", [f.fleet.draft])
		f.advance_service(450.0)
		check(id + ".collect", f.fund("collect", ["build/1"]).ok, true)
		f.fund("book", ["orbit", 0, f.fleet.clock_s + 0.125])
		f.advance_service(0.126)
		for repeat in 3:
			check(id + ".restore%d" % repeat, f.restored(), true)
		check(id + ".expiry", f.campaign.state.jobs["service/1"].status, "expired")
		check(id + ".ship", f.campaign.state.assets.keys(), ["flight-1"])
		var data := f.campaign.snapshot()
		data.steps[1].args[1] += 0.01
		_reject(f, data, id + ".tamper")


func _loom() -> void:
	var f := _kestrel()
	var sale: Dictionary = f.fleet.trade("accept", ["flight-1", "loom", 3, -1, true, 0])
	check("loom.contract", sale.ok, true)
	var booked := f.fund("book", ["loom", 0, -1.0])
	check("loom.offer", booked.ok, true)
	f.command("launch")
	f.advance_service(500.0)
	var plan: Dictionary = f.fleet.rendezvous()
	check("loom.plan", plan.ok, true)
	if not plan.ok:
		return
	check("loom.schedule", f.fleet.schedule(plan.nodes), true)
	f.advance_service(f.fleet.queue().remaining_s(f.fleet.active()))
	check("loom.approach", f.fleet.begin_approach(), true)
	f.advance_service(25.0)
	check("loom.no_premature", f.campaign.state.earned_mcr, 0)
	_restore(f, "approach")
	f.advance_service(600.0)
	check("loom.lock", f.fleet.port(0), "loom")
	check("loom.service", f.campaign.state.earned_mcr, 680000)
	var status: Dictionary = f.campaign.state.jobs[booked.id]
	check("loom.proof", status.evidence.origin, "port")
	check("loom.event", f.fleet.logbook[status.evidence.log - 1].event, "Locked")
	check("loom.inside_step", status.settled_s < f.fleet.clock_s, true)
	check("loom.empty_market", f.fleet.exchange.state.balance_mcr.carrier, 0)
	var before_mcr: int = f.campaign.state.cash_mcr
	check("loom.part", f.fleet.trade("deliver", [sale.id, 150000]).ok, true)
	f.campaign.sync(f)
	check("loom.remainder", f.fleet.trade("deliver", [sale.id, 0]).ok, true)
	f.campaign.sync(f)
	check("loom.one_fee", f.campaign.state.cash_mcr, before_mcr)
	check("loom.full_sale", f.fleet.exchange.state.balance_mcr.carrier, 600000)
	check("loom.no_duplicate", f.fleet.trade("deliver", [sale.id, 0]).ok, false)
	_restore(f, "docked")


func _planets() -> void:
	for destination in ["skein", "orra"]:
		var f := Cooperative.new()
		f.fund("start", [3500000])
		check(destination + ".carrier", f.add(Fleet.Route.carrier()), true)
		if destination == "skein":
			var before: int = f.campaign.state.cash_mcr
			check("skein.equip", f.fleet.fit_lander(), true)
			f.campaign.sync(f)
			check("skein.lander", before - f.campaign.state.cash_mcr, 87200)
		var booked := f.fund("book", [destination, 0, -1.0])
		f.command("launch")
		f.advance_service(1500.123)
		check(destination + ".depart", f.fleet.depart(destination), true)
		f.advance_service(0.5 * f.fleet.route().time_left())
		_restore(f, destination + ".transfer")
		f.advance_service(f.fleet.route().time_left())
		if destination == "skein":
			check("skein.no_orbital_credit", f.campaign.state.jobs[booked.id].status, "open")
			check("skein.detach", f.fleet.descend(), true)
			f.advance_service(f.fleet.route().time_left())
			check("skein.no_airdrop", f.campaign.state.jobs[booked.id].status, "open")
			f.advance_service(30)
		check(destination + ".location", f.fleet.port(0), destination)
		var topic: Dictionary = Ledger.Terms.TOPICS[destination]
		check(destination + ".paid", f.campaign.state.earned_mcr, topic.award_mcr)
		check(destination + ".paid_once", f.campaign.state.jobs[booked.id].status, "paid")
		_restore(f, destination + ".arrival")


func _initialize() -> void:
	_flight()
	_deadlines()
	_loss()
	_procurement()
	_legacy()
	_numbers()
	_fractional_orders()
	_loom()
	_planets()
	print("DONE ", count)
	quit(1 if failed else 0)

extends SceneTree

const Exchange = preload("res://core/trade/exchange.gd")
var failures := 0
var count := 0


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	if not ok:
		failures += 1
	count += 1
	print("CASE ", JSON.stringify({"id": "TRADE." + id, "ok": ok, "expected": expected,
		"actual": actual, "tolerance": 0.0}))


func _initialize() -> void:
	worked_shipment()
	station_views()
	field_use()
	warehouse()
	market()
	production()
	queue_changes()
	price_order()
	replay()
	mixed_journey()
	long_coast()
	print("DONE ", count)
	quit(1 if failures else 0)


func worked_shipment() -> void:
	var x := Exchange.new()
	var setup := Exchange.defaults()
	setup.ports.loom.capacity_g.filters = 150000
	setup.balance_mcr.loom = 600000
	check("log04.config", x.configure(setup), true)
	check("log04.stock", x.available_g("cairn", "filters"), 260000)
	check("log04.reserve", x.reserve("r1", "cairn", "loom", "filters", 200000, 3, 80).ok, true)
	check("log04.free", x.available_g("cairn", "filters"), 60000)
	check("log04.balance", x.state.balance_mcr.loom, 0)
	check("log04.escrow", x.state.contracts.r1.escrow_mcr, 600000)
	check("log04.short", x.reserve("r2", "cairn", "skein", "filters", 80000, 3, -1, false).reason, "stock")
	check("log04.pod", x.bind("tug", "empty").ok, true)
	check("log04.load", x.load_contract("load1", "r1", "tug").ok, true)
	check("log04.flight_mass", x.cargo_g("tug"), 200000)
	check("log04.no_remote", x.deliver("arrival", "r1").reason, "location")
	x.locate("arrive", "tug", "loom")
	check("log04.deadline", x.advance_to(80), true)
	var receipt := x.deliver("arrival", "r1")
	check("log04.paid", receipt.paid_mcr, 450000)
	check("log04.grams", receipt.grams, 150000)
	check("log04.retained", x.cargo_g("tug"), 50000)
	check("log04.left", x.state.contracts.r1.escrow_mcr, 150000)
	check("log04.retry", x.deliver("arrival", "r1"), receipt)
	var y := Exchange.new()
	check("log04.restore", y.restore(JSON.parse_string(JSON.stringify(x.snapshot()))), true)
	check("log04.replay", y.deliver("arrival", "r1"), receipt)
	y.advance_to(81)
	check("log04.expiry", y.state.contracts.r1.status, "expired")
	check("log04.buyer", y.state.balance_mcr.loom, 150000)
	check("log04.seller", y.state.balance_mcr.carrier, 450000)
	check("log04.origin", y.available_g("cairn", "filters"), 60000)
	check("log04.destination", y.available_g("loom", "filters"), 150000)
	check("log04.still_aboard", y.cargo_g("tug"), 50000)
	conserved(y, "log04")


func conserved(x, label: String) -> void:
	var totals: Dictionary = x.totals()
	check(label + ".mass", totals.inventory_g + totals.lost_g, totals.introduced_g)
	check(label + ".cash", totals.cash_mcr + totals.escrow_mcr, totals.initial_cash_mcr)


func field_use() -> void:
	var x := Exchange.new()
	var setup := Exchange.defaults()
	setup.ports.cairn.stock_g.clear()
	x.configure(setup)
	var pod := x.bind("Kestrel", "filters")
	check("field.bound", pod.ok, true)
	check("field.idempotent", x.bind("Kestrel", "filters"), pod)
	check("field.duplicate", x.bind("Kestrel", "relay").reason, "id_conflict")
	check("field.carried_mass", x.cargo_g("Kestrel"), 200000)
	check("field.stock_free", x.available_g("cairn", "filters"), 0)
	x.bind("Petrel", "survey")
	x.bind("Tower", "relay")
	check("field.variants", [x.cargo_g("Petrel"), x.cargo_g("Tower")], [500000, 1400000])
	check("field.offer", x.accept("a", "Kestrel", "loom", 3, 500, true, 120000).grams, 120000)
	check("field.uncommitted", x.free_cargo_g("Kestrel"), 80000)
	check("field.competitor", x.accept("b", "Kestrel", "skein", 4, -1, true, 90000).grams, 80000)
	check("field.reserved_all", x.free_cargo_g("Kestrel"), 0)
	check("field.no_double_sale", x.accept("c", "Kestrel", "orra").reason, "stock")
	check("field.reserved", x.unload("sell", "Kestrel", 1).reason, "stock")
	check("field.transit", x.locate("up", "Kestrel", "").ok, true)
	check("field.no_transit_sale", x.deliver("receipt", "a").reason, "location")
	x.locate("divert", "Kestrel", "skein")
	check("field.wrong_port", x.deliver("receipt", "a").reason, "location")
	check("field.partial", x.deliver("drop", "b", 15000).paid_mcr, 60000)
	check("field.remainder", x.deliver("drop2", "b").paid_mcr, 260000)
	check("field.exhausted", x.deliver("another", "b").reason, "contract")
	x.locate("dock", "Kestrel", "loom")
	check("field.arrival", x.deliver("receipt", "a").paid_mcr, 360000)
	check("field.empty", x.cargo_g("Kestrel"), 0)
	check("field.paid", x.state.balance_mcr.carrier, 680000)
	check("field.owner", x.available_g("loom", "filters", "loom"), 120000)
	check("field.no_resale", x.refill("take", "Kestrel", "filters", 1).reason, "stock")
	check("field.new", x.accept("survey", "Petrel", "orra").ok, true)
	check("field.loss", x.lose("accident", "Petrel").grams, 500000)
	check("field.loss_refund", x.state.balance_mcr.orra, setup.balance_mcr.orra)
	check("field.loss_contract", x.state.contracts.survey.status, "lost")
	check("field.loss_repeat", x.lose("second", "Petrel").reason, "pod")
	check("field.lost_pod", x.locate("fake", "Petrel", "orra").reason, "pod")
	check("field.loss_total", x.state.lost_g, 500000)
	check("field.insufficient_funds", x.accept("expensive", "Tower", "orra", 7).reason, "funds")
	conserved(x, "field")


func warehouse() -> void:
	var x := Exchange.new()
	var setup := Exchange.defaults()
	setup.ports.loom.capacity_g.filters = 150000
	x.configure(setup)
	x.bind("a", "empty", "cairn", 200000)
	x.bind("b", "empty", "loom", 100000)
	var r := x.reserve("r", "cairn", "loom", "filters", 200000, 3, -1, false)
	check("store.fixed", r.grams, 200000)
	check("store.partial", x.reserve("s", "cairn", "skein", "filters", 80000).grams, 60000)
	check("store.wrong_port", x.load_contract("try", "r", "b").reason, "location")
	x.locate("return", "b", "cairn")
	check("store.capacity", x.load_contract("try", "r", "b").reason, "capacity")
	check("store.available", x.available_g("cairn", "filters"), 0)
	x.load_contract("send", "r", "a")
	x.locate("arrive", "a", "loom")
	var before := x.state.duplicate(true)
	check("store.all_or_none", x.deliver("fixed", "r").reason, "capacity")
	check("store.all_or_none_intact", x.state == before, true)
	check("store.cancel_aboard", x.cancel("reject", "r").refund_mcr, 600000)
	check("store.cargo_remains", x.cargo_g("a"), 200000)
	check("store.unload", x.unload("part", "a", 50000).ok, true)
	check("store.free", x.available_g("loom", "filters", "carrier"), 50000)
	check("store.refill", x.refill("top", "a", "filters", 50000).ok, true)
	check("store.cancel_shelf", x.cancel("release", "s").refund_mcr, 180000)
	check("store.released", x.available_g("cairn", "filters"), 60000)
	check("store.no_refund_twice", x.cancel("twice", "s").reason, "closed")
	check("store.custody", x.refill("move", "b", "filters", 60000).ok, true)
	check("store.no_mix", x.refill("mix", "b", "survey", 1).reason, "capacity")
	check("store.splits", x.state.lots.values().any(func(lot): return lot.parent != ""), true)
	conserved(x, "store")


func market() -> void:
	var x := Exchange.new()
	x.order("small", "buy", "cairn", "loom", "filters", 100000, 3)
	x.order("high", "buy", "cairn", "skein", "filters", 70000, 5)
	x.order("other", "buy", "orra", "orra", "filters", 200000, 8)
	check("book.held", x.totals().escrow_mcr, 2250000)
	x.advance_to(1)
	var sale := x.order("sale", "sell", "cairn", "carrier", "filters", 120000, 2)
	check("book.best", sale.fills[0].bid, "high")
	check("book.first", sale.fills[0].paid_mcr, 350000)
	check("book.second", sale.fills[1].paid_mcr, 150000)
	check("book.port", x.state.orders.other.remaining_g, 200000)
	check("book.title", x.available_g("cairn", "filters", "skein"), 70000)
	check("book.carrier_cash", x.state.balance_mcr.carrier, 500000)
	check("book.escrow", x.state.orders.small.escrow_mcr, 150000)
	check("book.release", x.cancel("cancel", "small").refund_mcr, 150000)
	x.order("older", "sell", "cairn", "carrier", "filters", 40000, 4)
	x.advance_to(2)
	var savings := x.order("buy", "buy", "cairn", "loom", "filters", 40000, 10)
	check("book.seller_price", savings.fills[0].price_mcr_g, 4)
	check("book.savings", x.state.balance_mcr.loom, 5690000)
	check("book.cancel_external", x.cancel("release", "other").refund_mcr, 1600000)
	x.order("z", "sell", "cairn", "carrier", "filters", 30000, 3, 3)
	x.order("a", "sell", "cairn", "carrier", "filters", 30000, 3, 3)
	x.advance_to(3)
	var match_result := x.order("take", "buy", "cairn", "orra", "filters", 10000, 3)
	check("book.tie_id", match_result.fills[0].ask, "a")
	check("book.reservation", x.available_g("cairn", "filters", "carrier"), 40000)
	x.advance_to(4)
	check("book.expiry", x.available_g("cairn", "filters", "carrier"), 90000)
	check("book.expiry_order", [x.state.events[0].id, x.state.events[1].id], ["a", "z"])
	check("book.no_unfunded_bid", x.order("bad", "buy", "loom", "orra", "ore", 100, 9999999999).reason, "funds")
	conserved(x, "book")


func production() -> void:
	var x := Exchange.new()
	var setup := Exchange.defaults()
	setup.ports.cairn.stock_g = {"feed": 200000}
	setup.ports.cairn.capacity_g = {"waste": 35000}
	setup.ports.cairn.energy_j = 12345
	x.configure(setup)
	x.bind("tug", "empty")
	check("factory.not_ready", x.refill("take", "tug", "filters", 1).reason, "stock")
	check("factory.full", x.produce("large", "cairn", "filters", 2).reason, "capacity")
	check("factory.input_safe", x.available_g("cairn", "feed"), 200000)
	check("factory.begin", x.produce("press", "cairn", "filters").ok, true)
	check("factory.reserved", x.available_g("cairn", "feed"), 100000)
	check("factory.output_slot", x.room_g("cairn", "waste"), 0)
	x.advance_to(12000)
	check("factory.paused", x.state.jobs.press.progress_j, 12345)
	check("factory.unpowered", x.state.jobs.press.status, "unpowered")
	check("factory.depleted", x.state.ports.cairn.energy_j, 0)
	check("factory.nothing_yet", x.available_g("cairn", "filters"), 0)
	var saved := x.snapshot()
	var y := Exchange.new()
	check("factory.resume", y.restore(JSON.parse_string(JSON.stringify(saved))), true)
	check("factory.power", y.charge("recharge", "cairn", 47655).ok, true)
	y.advance_to(12476)
	check("factory.before", y.available_g("cairn", "filters"), 0)
	y.advance_to(12477)
	check("factory.output", y.available_g("cairn", "filters"), 65000)
	check("factory.waste", y.available_g("cairn", "waste"), 35000)
	check("factory.job", y.state.jobs.press.status, "complete")
	check("factory.after", y.refill("take", "tug", "filters", 65000).ok, true)
	check("factory.pod", y.cargo_g("tug"), 65000)
	check("factory.no_energy_minted", y.state.ports.cairn.energy_j, 0)
	conserved(y, "factory")
	var fast := Exchange.new()
	fast.produce("cairn", "cairn", "filters", 3)
	fast.produce("skein", "skein", "filters", 2)
	fast.produce("queue", "cairn", "filters", 2)
	fast.order("bid", "buy", "loom", "skein", "filters", 10000, 3, 599)
	fast.reserve("late", "cairn", "loom", "filters", 50000, 3, 1199)
	var slow := Exchange.new()
	slow.restore(fast.snapshot())
	for i in range(1, 3301):
		slow.advance_to(i)
	slow.advance_to(2592000)
	fast.advance_to(2592000)
	check("warp.state", fast.state == slow.state, true)
	check("warp.snapshot", fast.snapshot() == slow.snapshot(), true)
	check("warp.exhausted", fast.produce("next", "cairn", "filters").reason, "stock")
	check("warp.last_job", fast.state.jobs.queue.completed, 2)
	check("warp.30_days", fast.state.clock_s, 2592000)
	fast.advance_to(1000000000000)
	check("warp.no_free_mass", fast.state.lots, slow.state.lots)
	check("warp.rewind", fast.advance_to(0), false)
	conserved(fast, "warp")


func replay() -> void:
	var x := Exchange.new()
	var setup := Exchange.defaults()
	setup.balance_mcr.loom = 9007199254740993
	x.configure(setup)
	x.bind("@1", "filters")
	var revision: int = x.state.revision
	var args := ["@1", "loom", 3, -1, true, 0]
	var r := x.submit("alpha", "accept", args, revision)
	check("save.commit", r.ok, true)
	check("save.retry", x.submit("alpha", "accept", args, revision), r)
	check("save.stale", x.submit("beta", "accept", args, revision).reason, "stale")
	args[2] = 4
	check("save.id_collision", x.submit("alpha", "accept", args, revision).reason, "id_conflict")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(x.snapshot()))
	var y := Exchange.new()
	check("save.load", y.restore(saved), true)
	check("save.reproduced", x.state == y.state, true)
	check("save.int64", y.state.balance_mcr.loom, 9007199254140993)
	check("save.tag", y.cargo_g("@1"), 200000)
	var before := y.state.duplicate(true)
	var corrupt := saved.duplicate(true)
	corrupt.commands.append(corrupt.commands[0].duplicate(true))
	var altered := saved.duplicate(true)
	altered.commands[1][3][0] = "unknown"
	var bad_recipe := saved.duplicate(true)
	bad_recipe.setup.recipes.filters.output_g.waste = "@1"
	var invalid := [null, {}, false, saved.merged({"schema": 42}, true),
		saved.merged({"clock_s": "@-1"}, true), saved.merged({"clock_s": "@1x"}, true),
		saved.merged({"commands": [null]}, true), saved.merged({"extra": true}),
		corrupt, altered, bad_recipe]
	for i in invalid.size():
		check("save.invalid.%d" % i, y.restore(invalid[i]), false)
	check("save.rollback", y.state == before, true)
	check("save.untrusted_command", y.submit("cmd", "deliver", [false, 0]).reason, "command")
	conserved(y, "save")


func queue_changes() -> void:
	var x := Exchange.new()
	x.produce("press", "cairn", "filters", 3)
	x.produce("after", "cairn", "filters", 2)
	x.advance_to(700)
	check("queue.running", x.state.jobs.press.status, "running")
	check("queue.waiting", x.state.jobs.after.status, "queued")
	check("queue.cancel", x.cancel("undo", "press").ok, true)
	check("queue.active", x.state.jobs.after.status, "running")
	check("queue.spent_energy", x.state.ports.cairn.energy_j, 290000)
	check("queue.released", x.available_g("cairn", "feed"), 200000)
	check("queue.reserved", x.state.ports.cairn.reserved_space_g.filters, 130000)
	check("queue.cancel_repeat", x.cancel("again", "press").reason, "closed")
	x.advance_to(1900)
	check("queue.continue", x.state.jobs.after.status, "complete")
	check("queue.output", x.available_g("cairn", "filters"), 455000)
	check("queue.finished", x.cancel("closed", "after").reason, "closed")
	conserved(x, "queue")


func price_order() -> void:
	var x := Exchange.new()
	# Two competing reservations arrive out of order in one tick.
	var result := x.submit_batch({
		"z": {"kind": "reserve", "args": ["cairn", "skein", "filters", 150000, 3, -1, false]},
		"a": {"kind": "reserve", "args": ["cairn", "loom", "filters", 150000, 3, -1, false]},
	})
	check("batch.first", result.a.ok, true)
	check("batch.second", result.z.reason, "stock")
	x.order("costly", "sell", "cairn", "carrier", "filters", 50000, 5)
	x.order("cheap", "sell", "cairn", "carrier", "filters", 50000, 2)
	x.advance_to(5)
	var purchase := x.order("purchase", "buy", "cairn", "skein", "filters", 60000, 4)
	check("batch.lowest", purchase.fills[0].ask, "cheap")
	check("batch.price", purchase.fills[0].paid_mcr, 100000)
	check("batch.residual", purchase.escrow_mcr, 40000)
	purchase.fills[0].paid_mcr = 0
	check("batch.immutable", x.state.receipts.purchase.fills[0].paid_mcr, 100000)
	var copy := Exchange.new()
	check("batch.restore", copy.restore(JSON.parse_string(JSON.stringify(x.snapshot()))), true)
	check("batch.persistent", copy.state == x.state, true)
	conserved(copy, "batch")


func long_coast() -> void:
	# Quiet pods have no per-second work. Their number must not change the
	# duration, order or accounting of simultaneous expirations.
	var config := Exchange.defaults()
	for i in 96:
		var port := "island-%d" % i
		config.ports[port] = {"stock_g": {}, "energy_j": 0, "capacity_g": {}}
		config.balance_mcr[port] = 100000
	var x := Exchange.new()
	x.configure(config)
	for i in 10000:
		x.bind("pod-%d" % i, "empty")
	for port in x.state.ports:
		x.order(port, "buy", port, port, "filters", 10, 4, 2592000)
	x.advance_to(2592000)
	check("scale.ports", x.state.ports.size(), 100)
	check("scale.pods", x.state.pods.size(), 10000)
	check("scale.deadline", x.totals().escrow_mcr, 4000)
	x.advance_to(9007199254740993)
	check("scale.expirations", x.state.events.size(), 100)
	check("scale.refunded", x.totals().escrow_mcr, 0)
	check("scale.epoch", str(x.state.clock_s), "9007199254740993")
	conserved(x, "scale")


func mixed_journey() -> void:
	# A compact seed and first divergence index let another worker reproduce
	# interactions among simultaneous haulers without storing large goldens.
	var rng := RandomNumberGenerator.new()
	rng.seed = 71357
	var x := Exchange.new()
	for i in 3:
		x.bind("tug%d" % i, "filters")
	var first_bad := ""
	var contracts := []
	for i in 250:
		var id := "trip%d" % i
		var tag := "tug%d" % rng.randi_range(0, 2)
		var port: String = ["cairn", "loom", "skein", "orra"][rng.randi_range(0, 3)]
		var quantity := rng.randi_range(1, 20000)
		var deadline: int = x.state.clock_s + rng.randi_range(0, 30)
		match rng.randi_range(0, 7):
			0: x.locate(id, tag, port)
			1: x.refill(id, tag, "filters", quantity)
			2: x.unload(id, tag, quantity)
			3: x.order(id, "buy", "cairn", port, "filters", quantity, rng.randi_range(0, 5), deadline)
			4: x.order(id, "sell", "cairn", "carrier", "filters", quantity, rng.randi_range(0, 4))
			5:
				if x.accept(id, tag, port, 3, deadline, true, quantity).ok:
					contracts.append(id)
			6, 7:
				if not contracts.is_empty():
					var ref: String = contracts[rng.randi_range(0, contracts.size() - 1)]
					if i % 2:
						x.deliver(id, ref)
					else:
						x.cancel(id, ref)
		x.advance_to(x.state.clock_s + rng.randi_range(0, 4))
		var money := x.totals()
		if money.escrow_mcr + money.cash_mcr != money.initial_cash_mcr:
			first_bad = "money/" + id
		if money.inventory_g + money.lost_g != money.introduced_g:
			first_bad = "mass/" + id
		var reserved := {}
		for lot in x.state.lots.values():
			if lot.grams <= 0 or lot.tag.is_empty() == lot.port.is_empty():
				first_bad = "container/" + id
			if not lot.reservation.is_empty():
				reserved[lot.reservation] = reserved.get(lot.reservation, 0) + lot.grams
		for c in x.state.contracts.values():
			var held: int = c.remaining_g if c.status == "open" else 0
			if reserved.get(c.id, 0) != held or c.escrow_mcr != held * c.price_mcr_g:
				first_bad = "contract/" + id
		if i % 61 == 0:
			var restored := Exchange.new()
			if not restored.restore(JSON.parse_string(JSON.stringify(x.snapshot()))) or restored.state != x.state:
				first_bad = "replay/" + id
		if not first_bad.is_empty():
			break
	check("mixed.seed71357.first_divergence", first_bad, "")


func station_views() -> void:
	var x := Exchange.new()
	var recipe_book: Dictionary = x.recipes()
	recipe_book.filters.output_g.filters = 7
	check("views.recipe_copy", x.recipes().filters.output_g.filters, 65000)
	check("views.unknown_request", x.request("unknown"), [])
	check("views.unknown_port", x.port_mass_g("unknown"), 0)
	x.bind("tug", "filters")
	check("views.aboard_excluded", x.port_mass_g(""), 0)
	var original: int = x.port_mass_g("cairn")
	check("views.initial", original, 2660000)
	x.reserve("r", "cairn", "loom", "filters", 100000)
	x.produce("batch", "cairn", "filters")
	x.order("sell", "sell", "cairn", "carrier", "survey", 100000, 2)
	check("views.held", x.port_mass_g("cairn"), original)
	var request: Array = x.request("r")
	request[1][3] = 777
	check("views.request_copy", x.request("r")[1][3], 100000)
	x.advance_to(600)
	check("views.output", x.port_mass_g("cairn"), original)
	x.load_contract("load", "r", "tug")
	check("views.loading", x.port_mass_g("cairn"), original - 100000)
	x.locate("arrival", "tug", "loom")
	x.deliver("handoff", "r")
	check("views.receiving", x.port_mass_g("loom"), 100000)
	x.unload("transfer", "tug", 1234)
	check("views.multi_owner", x.port_mass_g("loom"), 101234)
	x.refill("refill", "tug", "filters", 1234)
	check("views.refill", x.port_mass_g("loom"), 100000)
	var replay := Exchange.new()
	check("views.restore", replay.restore(x.snapshot()), true)
	check("views.replayed_request", replay.request("r"), x.request("r"))
	check("views.replayed_mass", replay.port_mass_g("loom"), x.port_mass_g("loom"))

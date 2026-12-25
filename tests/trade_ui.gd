extends SceneTree
## Drive the exchange through real viewport input. The fixture supplies only
## the fleet boundary so this suite also runs without an active flight scene.

const Exchange = preload("res://core/trade/exchange.gd")
const View = preload("res://client/trade/exchange.gd")
const Receipts = preload("res://client/trade/receipts.gd")
const Units = preload("res://client/trade/units.gd")


class FleetFixture:
	var exchange := Exchange.new()
	var ships := []
	var selected := -1
	var clock_s := 0.0
	var requests := []

	func pod_tag(index: int) -> String:
		return "ship-%d" % (index + 1)

	func design() -> Dictionary:
		return {"name": "Kestrel"}

	func add(cargo: String) -> void:
		selected = ships.size()
		ships.append({})
		exchange.bind(pod_tag(selected), cargo)

	func trade(kind: String, args: Array) -> Dictionary:
		requests.append([kind, args.duplicate()])
		return exchange.submit("trade-%03d" % requests.size(), kind, args)


var fixture := FleetFixture.new()
var view := View.new()
var pages := []
var notes := []
var count := 0
var failures := 0


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	if not ok:
		failures += 1
	count += 1
	print("CASE ", JSON.stringify({"id": "TRADE_UI." + id, "ok": ok, "expected": expected,
		"actual": actual, "tolerance": 0.0}))


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	root.add_child(view)
	view.navigate.connect(func(id: String): pages.append(id))
	view.message.connect(func(note: String): notes.append(note))
	await booking()
	await warehouse()
	await market()
	await workshop()
	await history()
	await bad_input()
	await restored_selection()
	check("input.exact_int64", str(Units.grams("9223372036854775.807")), "9223372036854775807")
	check("input.display_int64", Units.kg(0x7fffffffffffffff), "9223372036854775.807 kg")
	check("input.no_quote_wrap", Units.quote(0x7fffffffffffffff, 2), "—")
	var operational := true
	for item in fixture.requests:
		if item[0] in ["locate", "bind", "lose"]:
			operational = false
	check("fleet.authority", operational, true)
	check("fleet.messages", not notes.is_empty(), true)
	print("DONE ", count)
	quit(1 if failures else 0)


func click(id: String) -> void:
	var button := view.get_node(id) as BaseButton
	if not button or not button.is_visible_in_tree() or button.disabled:
		check("unavailable." + id, false, true)
		return
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = button.get_global_rect().get_center()
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func inspect(page: String) -> void:
	await process_frame
	var seen := []
	var problems := []
	for child in view.get_children():
		if not child is Control or not child.is_visible_in_tree():
			continue
		var area: Rect2 = child.get_global_rect()
		if not Rect2(0, 72, 1280, 728).encloses(area):
			problems.append(child.name)
		if child.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		for other in seen:
			if area.intersects(other.get_global_rect()):
				problems.append(str(other.name) + "/" + str(child.name))
		seen.append(child)
	check("layout." + page, problems, [])
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var screenshot := root.get_texture().get_image()
		var shell := screenshot.get_pixel(30, 80)
		var sidebar := screenshot.get_pixel(35, 285)
		var tab := screenshot.get_pixel(211, 100)
		check("render." + page, sidebar.b > shell.b and tab.g > shell.g, true)
		if "--preview" in OS.get_cmdline_user_args():
			screenshot.save_png("user://exchange-" + page + ".png")


func booking() -> void:
	var x := fixture.exchange
	view.present(fixture)
	await inspect("empty")
	check("empty.accept", view.get_node("Accept").disabled, true)
	await click("GoYard")
	fixture.add("filters")
	view.present(fixture)
	await inspect("shipments")
	await click("GoFlight")
	await click("GoMap")
	check("navigation", pages, ["Yard", "Flight", "Map"])
	await click("Accept")
	check("accept.request", fixture.requests[0], ["accept", ["ship-1", "loom", 3, -1, true, 200000]])
	check("accept.debit", x.state.balance_mcr.loom, 5400000)
	check("accept.held", x.totals().escrow_mcr, 600000)
	check("accept.locked", x.free_cargo_g("ship-1"), 0)
	await inspect("booked")
	x.locate("leaving", "ship-1", "")
	view.present(fixture)
	check("transit.remote", view.get_node("Deliver").disabled, true)
	check("transit.unload", view.get_node("Unload").disabled, true)
	x.locate("arrival", "ship-1", "loom")
	view.present(fixture)
	var kg := view.get_node("DeliveryKg") as LineEdit
	kg.grab_focus()
	await process_frame
	for c in "150.001":
		var key := InputEventKey.new()
		key.pressed = true
		key.unicode = c.unicode_at(0)
		key.keycode = c.unicode_at(0) as Key
		root.push_input(key, true)
		key.pressed = false
		root.push_input(key, true)
	check("deliver.keyboard", kg.text, "150.001")
	await click("Deliver")
	check("deliver.partial", x.cargo_g("ship-1"), 49999)
	check("deliver.exact", x.state.balance_mcr.carrier, 450003)
	await inspect("partial")
	check("deliver.clear", view.get_node("DeliveryKg").text, "")
	await click("Deliver")
	check("deliver.pay", x.state.balance_mcr.carrier, 600000)
	check("deliver.stock", x.available_g("loom", "filters", "loom"), 200000)
	check("deliver.closed", view.get_node("Deliver").disabled, true)


func warehouse() -> void:
	var x := fixture.exchange
	fixture.add("empty")
	view.present(fixture)
	view.get_node("Quantity").text = "65.5"
	await click("NextDestination")
	await click("Partial")
	await click("Reserve")
	var c: Dictionary = x.state.contracts.values().back()
	check("reserve.destination", c.destination, "skein")
	check("reserve.whole", c.partial, false)
	check("reserve.stock", x.available_g("cairn", "filters"), 194500)
	await click("Load")
	check("load.aboard", x.cargo_g("ship-2"), 65500)
	await click("PrevContract")
	check("history.closed", view.get_node("Cancel").disabled, true)
	await click("NextContract")
	await click("Cancel")
	check("cancel.release", x.free_cargo_g("ship-2"), 65500)
	await click("Unload")
	check("unload.stock", x.available_g("cairn", "filters"), 260000)
	await click("NextCargo")
	view.get_node("Quantity").text = "0.001"
	await click("Refill")
	check("refill.gram", x.cargo_g("ship-2"), 1)
	check("refill.cargo", x.state.pods["ship-2"].cargo_id, "survey")
	await click("Unload")
	await click("PrevCargo")


func market() -> void:
	var x := fixture.exchange
	await click("Market")
	view.get_node("Quantity").text = "12"
	view.get_node("Price").text = "4"
	await click("Sell")
	check("market.ask", x.available_g("cairn", "filters", "carrier"), 248000)
	await click("NextAccount")
	await inspect("market")
	view.get_node("Quantity").text = "20"
	await click("Buy")
	check("market.cross", x.state.fills.size(), 1)
	check("market.sale", x.state.balance_mcr.carrier, 648000)
	check("market.change", x.totals().escrow_mcr, 32000)
	await click("CancelOrder")
	check("market.refund", x.totals().escrow_mcr, 0)
	await click("PrevAccount")
	await click("NextPort")
	await click("PrevPort")


func workshop() -> void:
	var x := fixture.exchange
	await click("Workshop")
	view.get_node("Batches").text = "2"
	await click("Produce")
	var job: Dictionary = x.state.jobs.values().back()
	check("production.started", job.status, "running")
	fixture.clock_s = 700.0
	x.advance_to(700)
	view.present(fixture)
	await inspect("workshop")
	check("production.progress", job.progress_j, 10000)
	await click("CancelJob")
	check("production.cancel", job.status, "cancelled")
	check("production.made", x.available_g("cairn", "filters", "carrier"), 313000)
	view.get_node("Joules").text = "70000"
	await click("Charge")
	check("production.charge", x.state.ports.cairn.energy_j, 360000)
	await click("NextRecipe")
	await click("PrevRecipe")


func history() -> void:
	await click("History")
	await inspect("history")
	var receipts: int = fixture.exchange.state.receipts.size()
	var entries := Receipts.chronological(fixture.exchange.state)
	check("history.count", entries.size(), fixture.exchange.state.revision)
	check("history.latest", entries[0].kind, "charge")
	check("history.first", entries.back().kind, "bind")
	check("history.automatic", entries[2].kind, "batch")
	check("history.energy", Receipts.details(fixture.exchange, entries[0]).Added, "70000 J")
	check("history.paid", Receipts.details(fixture.exchange, fixture.exchange.state.receipts["trade-002"]).Paid, "450.003 cr")
	for entry in entries:
		if Receipts.details(fixture.exchange, entry).is_empty():
			check("history.empty." + str(entry.id), false, true)
	await click("PrevPage")
	await click("Receipt0")
	await click("NextPage")
	check("history.read_only", fixture.exchange.state.receipts.size(), receipts)
	await click("Shipments")


func bad_input() -> void:
	var x := fixture.exchange
	var before := x.snapshot()
	var commands := fixture.requests.size()
	for invalid in ["0.0001", "-1", "3e2", "1..2", "9223372036854775.808", "1.-5", "+5"]:
		view.get_node("Quantity").text = invalid
		await click("Reserve")
	check("input.overflow", fixture.requests.size(), commands)
	view.get_node("Quantity").text = "0.25"
	view.get_node("Price").text = "1.2"
	await click("Reserve")
	view.get_node("Price").text = "2"
	view.get_node("Deadline").text = "9223372036854775808"
	await click("Reserve")
	check("input.price_epoch", fixture.requests.size(), commands)
	view.get_node("Deadline").text = "600"
	await click("Reserve")
	check("input.past", x.snapshot() == before, true)
	view.get_node("Deadline").text = "750"
	await click("Reserve")
	check("input.quarter", x.totals().escrow_mcr, 500)
	x.advance_to(751)
	fixture.clock_s = 751.0
	view.present(fixture)
	check("input.expired", view.get_node("Cancel").disabled, true)
	check("input.return", x.totals().escrow_mcr, 0)


func restored_selection() -> void:
	var fresh := Exchange.new()
	fresh.bind("ship-1", "survey")
	fixture.selected = 0
	fixture.clock_s = 0.0
	check("restore.valid", fixture.exchange.restore(fresh.snapshot()), true)
	view.present(fixture)
	await process_frame
	check("restore.stale_cancel", view.get_node("Cancel").visible, false)
	check("restore.survey_default", view.get_node("Quantity").text, "500")
	check("restore.new_terms", view.get_node("Deadline").text, "")
	await click("Accept")
	check("restore.same_instance", fixture.exchange.totals().escrow_mcr, 1500000)
	fixture.exchange = Exchange.new()
	fixture.selected = -1
	fixture.ships.clear()
	view.present(fixture)
	await click("History")
	check("restore.empty_feed", view.get_node("Receipt0").visible, false)

extends Control
const UI = preload("res://client/program/palette.gd")
const Chart = preload("res://client/program/island_chart.gd")
const Aircraft = Chart.Aircraft
const Cargo = preload("res://core/trade/exchange.gd").CARGO_G
signal navigate(id: String)
signal message(value: String)
var world
var origins := ["cairn", "shoal", "alder"]
var cargo := ["survey", "filters", "relay", "empty"]
var from_id := 0
var to_id := 1
var goods := 0
var fields := {}
var chart := Chart.new()


func _ready() -> void:
	for area in [Rect2(23, 94, 290, 682), Rect2(329, 94, 603, 523), Rect2(329, 632, 603, 144), Rect2(948, 94, 308, 682)]:
		UI.panel(self, area, UI.PANEL)
	UI.text(self, Rect2(43, 111, 258, 27), "FLIGHT DISPATCH", 15, UI.SEA)
	UI.text(self, Rect2(43, 148, 252, 50), "Sea lanes", 34)
	UI.text(self, Rect2(43, 204, 260, 30), "Petrel   /   Amphibious carrier", 16, UI.SUB)
	for i in 3:
		var y := 268 + 102 * i
		var id: String = ["Origin", "Destination", "Cargo"][i]
		UI.text(self, Rect2(43, y, 250, 24), ["FROM DECK", "FLY TO", "PAYLOAD"][i], 13, UI.SUB)
		UI.button(self, "Prev" + id, Rect2(43, y + 32, 40, 41), "←", cycle.bind(i, -1))
		UI.button(self, "Next" + id, Rect2(252, y + 32, 40, 41), "→", cycle.bind(i, 1))
		fields[id] = UI.text(self, Rect2(83, y + 32, 169, 41), "", 17)
		fields[id].horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fields.mass = UI.text(self, Rect2(43, 572, 255, 31), "", 16, UI.SUN)
	fields.range_label = UI.text(self, Rect2(43, 606, 255, 30), "", 16, UI.SUB)
	UI.button(self, "Prepare", Rect2(43, 647, 249, 47), "Prepare new aircraft", prepare, true)
	UI.button(self, "Home", Rect2(43, 707, 249, 44), "Program", navigate.emit.bind("Home"))
	UI.text(self, Rect2(348, 111, 321, 27), "ARCHIPELAGO   /   LIVE POSITIONS", 14, UI.SEA)
	fields.clock = UI.text(self, Rect2(670, 111, 236, 27), "", 15, UI.SUB, true)
	chart.name = "Chart"
	chart.position = Vector2(342, 153)
	chart.size = Vector2(576, 451)
	chart.choose.connect(select)
	add_child(chart)
	UI.text(self, Rect2(349, 645, 250, 28), "STORES   /   ALL GOODS", 13, UI.SEA)
	for i in 4:
		var key: String = ["cairn", "shoal", "alder", "tender"][i]
		UI.text(self, Rect2(349 + i * 143, 682, 139, 25), key.capitalize(), 15, UI.SUB)
		fields[key] = UI.text(self, Rect2(349 + i * 143, 711, 139, 42), "", 19)
	UI.text(self, Rect2(969, 110, 142, 35), "AIR FLEET", 15, UI.SEA)
	UI.button(self, "Prev", Rect2(1141, 106, 40, 39), "←", switch.bind(-1))
	UI.button(self, "Next", Rect2(1193, 106, 40, 39), "→", switch.bind(1))
	fields.name = UI.text(self, Rect2(969, 163, 268, 43), "", 24)
	fields.status = UI.text(self, Rect2(970, 210, 266, 30), "", 16, UI.SUN)
	for i in 5:
		var y := 261 + i * 38
		UI.text(self, Rect2(970, y, 119, 30), ["Destination", "Fuel", "Payload", "Held", "Balance"][i], 15, UI.SUB)
		fields[i] = UI.text(self, Rect2(1072, y, 161, 30), "", 16, UI.TEXT, true)
	fields.note = UI.text(self, Rect2(970, 458, 265, 102), "", 15)
	fields.note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.button(self, "Book", Rect2(970, 574, 264, 46), "Book shipment", book)
	UI.button(self, "Trade", Rect2(970, 635, 264, 46), "Manage cargo", navigate.emit.bind("Trade"))
	UI.button(self, "Cockpit", Rect2(970, 696, 264, 55), "Open cockpit   →", navigate.emit.bind("Air"), true, 18)


func cycle(index: int, delta: int) -> void:
	match index:
		0: from_id = posmod(from_id + delta, origins.size())
		1: to_id = posmod(to_id + delta, origins.size())
		2: goods = posmod(goods + delta, cargo.size())
	present(world)


func select(i: int) -> void:
	if i >= 0 and i < world.aircraft.size():
		world.air.selected = i
		present(world)


func switch(delta: int) -> void:
	select(world.air.selected + delta)


func prepare() -> void:
	if not world.create_plane(cargo[goods], origins[from_id], origins[to_id]):
		message.emit("Check the aircraft load")
		return
	message.emit("Secured to " + origins[from_id].capitalize())
	present(world)


func book() -> void:
	var s: Dictionary = world.air.active().state
	var tag: String = world.air.tag(world.air.selected)
	var response: Dictionary = world.trade("accept", [tag, s.decks[s.destination].id, 3, -1, true, 0])
	message.emit("Order booked" if response.ok else "Check terms in Trade")
	present(world)


func present(fleet) -> void:
	world = fleet
	var ledger = fleet.exchange
	var i: int = world.air.selected
	var plane = world.air.active()
	var tag: String = world.air.tag(i)
	var s: Dictionary = plane.state if plane else {}
	var stock: int = ledger.cargo_g(tag) if plane else 0
	var free: int = ledger.free_cargo_g(tag) if plane else 0
	fields.Origin.text = origins[from_id].capitalize()
	fields.Destination.text = origins[to_id].capitalize()
	fields.Cargo.text = cargo[goods].capitalize()
	fields.mass.text = "%.1f kg   /   New load" % (Cargo[cargo[goods]] * 0.001)
	chart.present(world, origins[from_id], origins[to_id])
	fields.range_label.text = "%s   •   Direct distance" % UI.distance(chart.start.distance_to(chart.finish) / chart.scale_px)
	fields.name.text = "P%02d   /   Petrel" % (i + 1) if plane else "No flights yet"
	fields.clock.text = UI.clock(world.clock_s)
	for key in ["cairn", "shoal", "alder", "tender"]:
		fields[key].text = "%.1f kg" % (ledger.port_mass_g(key) * 0.001)
	fields.status.text = (s.surface.capitalize() if s.surface != "deck" else s.deck_id.capitalize()) + "   /   " + s.phase.capitalize() if plane else "Choose an origin and load"
	fields[0].text = s.decks[s.destination].name if plane else "—"
	fields[1].text = "%.1f kg" % s.fuel_kg if plane else "—"
	fields[2].text = "%.3f kg" % (stock * 0.001) if plane else "—"
	fields[3].text = "%.3f kg" % ((stock - free) * 0.001) if plane else "—"
	fields[4].text = "%.2f cr" % (ledger.state.balance_mcr.carrier * 0.001)
	$Prev.disabled = i <= 0
	$Next.disabled = i + 1 >= world.aircraft.size()
	$Trade.disabled = not plane
	$Cockpit.disabled = not plane
	$Book.disabled = free <= 0
	fields.note.text = "Prepare a Petrel, book the load or adjust its terms in Trade. Use Guide and advance time from the cockpit."
	if plane and stock == 0:
		fields.note.text = "The hold is empty. Use Manage cargo to load warehouse stock, or fly back with a lighter aircraft."
	elif plane and stock > free:
		var orders: Array = world.air.orders(ledger, i)
		fields.note.text = "Reserved for %s. Select Guide, then advance time. Deliver after touchdown or split the shipment in Trade." % orders.front().destination.capitalize() if orders else "Check cargo status in Trade."
	elif plane:
		fields.note.text = "Book the free cargo for %.2f credits or choose your terms in Trade. You can fly without a contract." % (free * 0.003)

extends Control
## Exchange desk. The fleet owns both the clock and physical berth changes.
## Selection, text in progress and transient confirmations are local to the view.

signal navigate(page: String)
signal message(text: String)

const UI = preload("res://client/program/palette.gd")
const Units = preload("res://client/trade/units.gd")
const Receipts = preload("res://client/trade/receipts.gd")
const Art = preload("res://client/trade/port_art.gd")
const TABS := ["Shipments", "Market", "Workshop", "History"]
const PORT_LABELS := {"cairn": "Vela sea decks", "loom": "Orbital lab", "skein": "Surface base", "orra": "Outer port",
	"shoal": "Reef airstrip", "alder": "Northern airstrip", "tender": "Rescue tender"}
const ROWS := 8
const ERROR_TEXT := {
	"stock": "Insufficient free stock. Check the owner and quantity.",
	"location": "Physical transfer requires the vessel at the correct port.",
	"capacity": "Check cargo type, receiving space and partial delivery terms.",
	"funds": "The buyer cannot cover that amount.",
	"expired": "The deadline is earlier than the current clock.",
	"quantity": "This exceeds the amount still owed.",
	"overflow": "The ledger cannot represent that amount.",
	"closed": "This record has already closed.",
	"pod": "Select an available cargo pod.",
	"contract": "Check the selected shipment and its current status.",
}

var _world
var _exchange
var _presented_state := {}
var _tab := "Shipments"
var _tag := ""
var _last_port := ""
var _port := "cairn"
var _destination := "loom"
var _cargo := "filters"
var _recipe := "filters"
var _account := "carrier"
var _contract_id := ""
var _order_id := ""
var _job_id := ""
var _page := 0
var _row := 0
var _buttons := {}
var _inputs := {}
var _visible_on := {}
var _partial: CheckBox
var _notice := ""
var _changes := ""
var _failure := false
var _history := []
var _last_revision := -1
var _recipe_book := {}


func _ready() -> void:
	size = Vector2(1280, 800)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in TABS.size():
		_button(TABS[i], TABS[i], Rect2(194 + 130 * i, 94, 122, 42), _open.bind(TABS[i]))
	_button("GoFlight", "Flight  →", Rect2(44, 384, 132, 42), navigate.emit.bind("Flight"))
	_button("GoMap", "Map", Rect2(186, 384, 134, 42), navigate.emit.bind("Map"))
	_button("GoYard", "Shipyard  →", Rect2(44, 384, 132, 42), navigate.emit.bind("Yard"))
	_button("GoHome", "Program", Rect2(186, 384, 134, 42), navigate.emit.bind("Home"))
	_arrows("Port", 44, 319, 508)
	_arrows("Cargo", 44, 319, 562)
	_button("Refill", "Refill", Rect2(44, 648, 132, 42), _transfer.bind(true), "Shipments")
	_button("Unload", "Unload", Rect2(186, 648, 134, 42), _transfer.bind(false), "Shipments")
	_button("Transfer", "Manage cargo  →", Rect2(44, 648, 276, 42), _open.bind("Shipments"), "Market Workshop History")
	_arrows("Destination", 664, 844, 336, "Shipments")
	_field("Quantity", Rect2(381, 513, 140, 42), "200", "", "Shipments Market")
	_field("Price", Rect2(535, 513, 135, 42), "3", "", "Shipments Market")
	_field("Deadline", Rect2(684, 513, 159, 42), "", "No expiry", "Shipments Market")
	_partial = CheckBox.new()
	_partial.name = "Partial"
	_partial.position = Vector2(376, 570)
	_partial.size = Vector2(216, 40)
	_partial.text = "Allow partial loads"
	_partial.button_pressed = true
	_partial.tooltip_text = "Accept available stock and permit split deliveries."
	_partial.add_theme_color_override("font_color", UI.TEXT)
	_partial.add_theme_color_override("font_hover_color", UI.SEA)
	_partial.add_theme_color_override("checkbox_checked_color", UI.SEA)
	_partial.add_theme_font_size_override("font_size", 16)
	_partial.toggled.connect(func(_value: bool): queue_redraw())
	add_child(_partial)
	_visible_on[_partial] = "Shipments"
	_pair("Accept", "Accept aboard", "Reserve", "Reserve stock", "Shipments")
	_arrows("Contract", 1152, 1236, 181, "Shipments")
	_button("Load", "Load reservation", Rect2(903, 585, 332, 44), _submit.bind("Load"), "Shipments", true)
	_field("DeliveryKg", Rect2(903, 585, 137, 44), "", "All remaining", "Shipments")
	_button("Deliver", "Deliver", Rect2(1051, 585, 184, 44), _submit.bind("Deliver"), "Shipments", true)
	_button("Cancel", "Cancel shipment", Rect2(903, 645, 332, 44), _cancel.bind("Contract"), "Shipments")
	_arrows("Account", 381, 843, 217, "Market")
	_pair("Buy", "Place bid", "Sell", "Offer stock", "Market")
	_arrows("Order", 1152, 1236, 181, "Market")
	_button("CancelOrder", "Cancel order", Rect2(903, 645, 332, 44), _cancel.bind("Order"), "Market")
	_arrows("Recipe", 381, 843, 217, "Workshop")
	_field("Batches", Rect2(381, 503, 144, 42), "1", "", "Workshop")
	_field("Joules", Rect2(381, 619, 144, 42), "60000", "", "Workshop")
	_button("Produce", "Queue production", Rect2(540, 503, 303, 42), _submit.bind("Produce"), "Workshop", true)
	_button("Charge", "Add external power", Rect2(540, 619, 303, 42), _submit.bind("Charge"), "Workshop")
	_arrows("Job", 1152, 1236, 181, "Workshop")
	_button("CancelJob", "Stop job", Rect2(903, 645, 332, 44), _cancel.bind("Job"), "Workshop")
	_arrows("Page", 758, 843, 181, "History")
	for i in ROWS:
		var b := _button("Receipt%d" % i, "", Rect2(381, 240 + 56 * i, 462, 49), _select_row.bind(i), "History")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
	_refresh()


func _button(id: String, copy: String, rect: Rect2, action: Callable, tabs := "", accent := false) -> Button:
	var button := UI.button(self, id, rect, copy, action, accent)
	_buttons[id] = button
	_visible_on[button] = tabs
	return button


func _pair(first: String, a: String, second: String, b: String, tab: String) -> void:
	_button(first, a, Rect2(381, 642, 225, 47), _submit.bind(first), tab, true)
	_button(second, b, Rect2(618, 642, 225, 47), _submit.bind(second), tab)


func _arrows(key: String, x: int, end: int, y: int, tabs := "") -> void:
	for step in [-1, 1]:
		var id := ("Prev" if step < 0 else "Next") + key
		var b := _button(id, "‹" if step < 0 else "›", Rect2(x if step < 0 else end - 37, y, 37, 37),
			_cycle.bind(key, step), tabs)
		b.add_theme_font_size_override("font_size", 24)
		b.tooltip_text = ("Previous " if step < 0 else "Next ") + key.to_lower()


func _field(id: String, rect: Rect2, initial: String, hint: String, tabs: String) -> void:
	var field := LineEdit.new()
	field.name = id
	field.position = rect.position
	field.size = rect.size
	field.text = initial
	field.placeholder_text = hint
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.add_theme_color_override("font_color", UI.TEXT)
	field.add_theme_color_override("font_placeholder_color", UI.SUB)
	field.add_theme_font_size_override("font_size", 16)
	field.add_theme_stylebox_override("normal", UI.box(UI.DARK, 7, UI.EDGE))
	field.add_theme_stylebox_override("focus", UI.box(Color.TRANSPARENT, 7, UI.SEA))
	field.text_changed.connect(func(_value: String): queue_redraw())
	add_child(field)
	_inputs[id] = field
	_visible_on[field] = tabs


func present(world, air_tag := "") -> void:
	# A restore can replace the state of an existing Exchange instance.
	var replaced: bool = _exchange != world.exchange or not is_same(_presented_state, world.exchange.state)
	_world = world
	_exchange = world.exchange
	_presented_state = _exchange.state
	var tag: String = world.pod_tag(world.selected) if world.selected >= 0 else ""
	if air_tag:
		tag = air_tag
	_buttons.GoFlight.text = "Cockpit  →" if air_tag else "Flight  →"
	_buttons.GoMap.text = "Airfield" if air_tag else "Map"
	var pod: Dictionary = _exchange.state.pods.get(tag, {})
	var current: String = pod.get("port", "")
	var changed := replaced or tag != _tag
	if replaced:
		_contract_id = ""
		_order_id = ""
		_job_id = ""
		_page = 0
		_row = 0
		_notice = ""
		_changes = ""
		_account = "carrier"
		_inputs.Price.text = "3"
		_inputs.Deadline.clear()
		_inputs.Batches.text = "1"
		_inputs.Joules.text = "60000"
		_partial.button_pressed = true
		_port = _valid("cairn", _exchange.state.ports.keys())
		_destination = _valid("loom", _exchange.state.ports.keys())
		_last_revision = -1
		_recipe_book = _exchange.recipes()
		_recipe = _valid("filters", _recipe_book.keys())
	if changed:
		_notice = ""
		if air_tag:
			var pilot: Dictionary = world.air.active().state
			var target: String = pilot.decks[pilot.destination].id
			if current == target:
				target = pilot.decks[0].id if current != pilot.decks[0].id else pilot.decks[1].id
			_destination = _valid(target, _exchange.state.ports.keys())
		elif _tag.begins_with("air-"):
			_destination = _valid("loom", _exchange.state.ports.keys())
		_tag = tag
		_cargo = pod.get("cargo_id", "filters")
		if _cargo == "empty":
			_cargo = "filters"
		var grams: int = _exchange.free_cargo_g(tag)
		_inputs.Quantity.text = Units.decimal(grams) if grams > 0 else "200"
		_inputs.DeliveryKg.clear()
		_contract_id = ""
		for contract in _exchange.state.contracts.values():
			if contract.tag == tag and contract.status == "open":
				_contract_id = contract.id
	if changed or _last_port != current:
		_last_port = current
		if not current.is_empty():
			_port = current
	_refresh()


static func _valid(id: String, options: Array) -> String:
	return id if options.has(id) else ("" if options.is_empty() else options[0])


func _options(key: String) -> Array:
	var state: Dictionary = _exchange.state
	match key:
		"Port", "Destination":
			var ports: Array = state.ports.keys()
			# Preserve the voyage order for the demonstration ports.
			var sequence := []
			for id in PORT_LABELS:
				if id in ports:
					sequence.append(id)
					ports.erase(id)
			return sequence + ports
		"Account": return state.balance_mcr.keys()
		"Recipe": return _recipe_book.keys()
		"Contract": return state.contracts.keys()
		"Order": return state.orders.keys()
		"Job": return state.jobs.keys()
		"Cargo":
			var ids := {"filters": true, "survey": true, "relay": true, "feed": true, "waste": true}
			for lot in state.lots.values():
				ids[lot.cargo_id] = true
			for r in _recipe_book.values():
				ids.merge(r.input_g)
				ids.merge(r.output_g)
			return ids.keys()
	return []


func _cycle(key: String, step: int) -> void:
	if key == "Page":
		_page -= step
		_row = 0
	else:
		var current := {"Port": _port, "Destination": _destination, "Cargo": _cargo,
			"Account": _account, "Recipe": _recipe, "Contract": _contract_id, "Order": _order_id, "Job": _job_id}
		var options := _options(key)
		if options.is_empty():
			return
		var id: String = options[posmod(options.find(current[key]) + step, options.size())]
		match key:
			"Port": _port = id
			"Destination": _destination = id
			"Cargo": _cargo = id
			"Account": _account = id
			"Recipe": _recipe = id
			"Contract":
				_contract_id = id
				_inputs.DeliveryKg.clear()
			"Order": _order_id = id
			"Job": _job_id = id
	_refresh()


func _open(tab: String) -> void:
	_tab = tab
	_notice = ""
	_page = 0
	_row = 0
	_refresh()


func _select_row(i: int) -> void:
	_row = i
	_refresh()


func _update_history() -> void:
	if _last_revision != _exchange.state.revision:
		_history = Receipts.chronological(_exchange.state)
		_last_revision = _exchange.state.revision
	var start := _page * ROWS
	var available := mini(ROWS, _history.size() - start)
	_row = clampi(_row, 0, maxi(0, available - 1))
	_buttons.PrevPage.disabled = start + ROWS >= _history.size()
	_buttons.NextPage.disabled = _page == 0
	for i in ROWS:
		var button: Button = _buttons["Receipt%d" % i]
		button.visible = i < available
		if button.visible:
			var r: Dictionary = _history[start + i]
			button.text = "    %s s      %s      /      %s" % [r.time_s, r.kind.capitalize(), r.id]
			UI.paint(button, UI.SEA if _row == i else UI.EDGE, UI.DARK if _row == i else UI.TEXT)


func _refresh() -> void:
	for control in _visible_on:
		var tabs: String = _visible_on[control]
		control.visible = _exchange != null and (not tabs or tabs.contains(_tab))
	if _exchange == null:
		return
	for tab in TABS:
		UI.paint(_buttons[tab], UI.SEA if tab == _tab else UI.EDGE, UI.DARK if tab == _tab else UI.TEXT)
	var state: Dictionary = _exchange.state
	var pod: Dictionary = state.pods.get(_tag, {})
	var aboard: bool = not pod.is_empty() and not pod.lost
	_buttons.GoFlight.visible = aboard
	_buttons.GoMap.visible = aboard
	_buttons.GoYard.visible = not aboard
	_buttons.GoHome.visible = not aboard
	_buttons.Refill.disabled = not aboard or not _port or pod.port != _port
	_buttons.Unload.disabled = _buttons.Refill.disabled or _exchange.free_cargo_g(_tag) == 0
	_buttons.Accept.disabled = not aboard or not _destination or _exchange.free_cargo_g(_tag) == 0
	_buttons.Reserve.disabled = not _port or not _destination
	_buttons.Buy.disabled = not _port
	_buttons.Sell.disabled = not _port
	_buttons.Produce.disabled = not _port or not _recipe
	_buttons.Charge.disabled = not _port
	for key in ["Port", "Destination", "Recipe", "Contract", "Order", "Job", "Account"]:
		var many := _options(key).size() > 1
		_buttons["Prev" + key].disabled = not many
		_buttons["Next" + key].disabled = not many
	if not _contract_id and not state.contracts.is_empty():
		_contract_id = state.contracts.keys().back()
	if not _order_id and not state.orders.is_empty():
		_order_id = state.orders.keys().back()
	if not _job_id and not state.jobs.is_empty():
		_job_id = state.jobs.keys().back()
	var c: Dictionary = state.contracts.get(_contract_id, {})
	var active: bool = c.get("status", "") == "open"
	var loaded: bool = active and not c.tag.is_empty()
	_buttons.Load.visible = _tab == "Shipments" and active and not loaded
	_buttons.Load.disabled = not aboard or not active or pod.port != c.origin
	_buttons.Deliver.visible = _tab == "Shipments" and loaded
	_buttons.Deliver.disabled = not loaded or state.pods[c.tag].port != c.destination
	_inputs.DeliveryKg.visible = _buttons.Deliver.visible
	_inputs.DeliveryKg.editable = loaded and c.partial
	_buttons.Cancel.visible = _tab == "Shipments" and not c.is_empty()
	_buttons.Cancel.disabled = not active
	_buttons.CancelOrder.visible = _tab == "Market" and _order_id != ""
	_buttons.CancelOrder.disabled = state.orders.get(_order_id, {}).get("status") != "open"
	_buttons.CancelJob.visible = _tab == "Workshop" and _job_id != ""
	_buttons.CancelJob.disabled = state.jobs.get(_job_id, {}).get("status") not in ["running", "queued", "unpowered"]
	if _tab == "History":
		_update_history()
	queue_redraw()


func _transfer(refilling: bool) -> void:
	var amount := Units.grams(_inputs.Quantity.text)
	if amount <= 0:
		_error("Enter a positive quantity in kg, down to one gram.")
		return
	if refilling:
		_send("refill", [_tag, _cargo, amount])
	else:
		_send("unload", [_tag, amount])


func _cancel(key: String) -> void:
	_send("cancel", [{"Contract": _contract_id, "Order": _order_id, "Job": _job_id}[key]])


func _submit(id: String) -> void:
	match id:
		"Load":
			_send("load", [_contract_id, _tag])
		"Deliver":
			var text: String = _inputs.DeliveryKg.text.strip_edges()
			var amount := Units.grams(text) if text else 0
			if text and amount <= 0:
				_error("Enter positive kg or leave blank for the whole shipment.")
			else:
				_send("deliver", [_contract_id, amount])
		"Produce", "Charge":
			var number := Units.integer(_inputs.Batches.text if id == "Produce" else _inputs.Joules.text)
			if number <= 0:
				_error("Enter a positive whole number of batches or joules.")
			elif id == "Produce":
				_send("produce", [_port, _recipe, number])
			else:
				_send("charge", [_port, number])
		_:
			var amount := Units.grams(_inputs.Quantity.text)
			var price := Units.integer(_inputs.Price.text)
			var end: String = _inputs.Deadline.text.strip_edges()
			var deadline := Units.integer(end) if end else -1
			var partial := _partial.button_pressed
			if amount <= 0:
				_error("Enter positive kg, with up to three decimal places.")
			elif price < 0:
				_error("Enter a whole number of credits per kg.")
			elif end and deadline < 0:
				_error("Enter an absolute whole second or leave the deadline blank.")
			elif id == "Accept":
				_send("accept", [_tag, _destination, price, deadline, partial, amount])
			elif id == "Reserve":
				_send("reserve", [_port, _destination, _cargo, amount, price, deadline, partial])
			else:
				_send("order", [id.to_lower(), _port, _account, _cargo, amount, price, deadline])


func _error(text: String) -> void:
	_notice = text
	_changes = ""
	_failure = true
	message.emit(text)
	queue_redraw()


func _send(kind: String, args: Array) -> void:
	var before: Dictionary = _exchange.state.balance_mcr.duplicate()
	var held: int = _exchange.totals().escrow_mcr
	var receipt: Dictionary = _world.trade(kind, args)
	_exchange = _world.exchange
	_presented_state = _exchange.state
	if not receipt.ok:
		_error(ERROR_TEXT.get(receipt.reason, str(receipt.reason).capitalize()))
		return
	_failure = false
	_notice = "%s   /   %s" % [receipt.id, kind.capitalize()]
	match kind:
		"accept", "reserve":
			_contract_id = receipt.id
			_inputs.DeliveryKg.clear()
			_notice += "   ·   " + Units.kg(receipt.grams)
		"load":
			_notice += "   ·   " + Units.kg(receipt.grams)
		"deliver":
			_notice = "Delivered %s   ·   Paid %s" % [Units.kg(receipt.grams), Units.cash(receipt.paid_mcr)]
			_inputs.DeliveryKg.clear()
		"order":
			_order_id = receipt.id
			_notice += "   ·   %d fills" % receipt.fills.size()
		"produce": _job_id = receipt.id
	var after: Dictionary = _exchange.state.balance_mcr
	var differences := PackedStringArray()
	for id in before:
		if before[id] != after[id]:
			differences.append("%s   %s → %s" % [id.capitalize(), Units.decimal(before[id]), Units.cash(after[id])])
	var now: int = _exchange.totals().escrow_mcr
	if now != held:
		differences.append("Escrow   %s → %s" % [Units.decimal(held), Units.cash(now)])
	_changes = "     /     ".join(differences) if differences else "No cash change"
	_refresh()
	message.emit(_notice)


func _label(x: int, y: int, width: int, copy: String, px := 16, color := UI.TEXT,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font := ThemeDB.fallback_font
	if font.get_string_size(copy, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		while px > 13 and font.get_string_size(copy, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
			px -= 1
		if font.get_string_size(copy, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
			var start := 0
			var end := copy.length()
			while start + 1 < end:
				var middle := (start + end) >> 1
				if font.get_string_size(copy.left(middle) + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
					end = middle
				else:
					start = middle
			copy = copy.left(start) + "…"
	draw_string(font, Vector2(x, y), copy, align, width, px, color)


func _right(x: int, y: int, width: int, copy: String, px := 16, color := UI.TEXT) -> void:
	_label(x, y, width, copy, px, color, HORIZONTAL_ALIGNMENT_RIGHT)


func _center(x: int, y: int, width: int, copy: String, px := 16, color := UI.TEXT) -> void:
	_label(x, y, width, copy, px, color, HORIZONTAL_ALIGNMENT_CENTER)


func _card(x: int, y: int, width: int, height: int, color := UI.PANEL) -> void:
	draw_style_box(UI.box(color, 12, UI.EDGE), Rect2(x, y, width, height))


func _rule(x: int, y: int, width: int) -> void:
	draw_line(Vector2(x, y), Vector2(x + width, y), UI.EDGE)


func _meter(x: int, y: int, width: int, part: int, total: int, color := UI.SEA) -> void:
	draw_style_box(UI.box(UI.EDGE, 4), Rect2(x, y, width, 8))
	if part > 0 and total > 0:
		draw_style_box(UI.box(color, 4), Rect2(x, y, width * float(part) / total, 8))


func _draw() -> void:
	if _exchange == null:
		return
	draw_rect(Rect2(0, 72, 1280, 728), UI.DARK)
	_label(25, 124, 160, "Exchange", 29)
	_label(765, 105, 223, "CARRIER CASH", 13, UI.SUB)
	_label(765, 134, 223, Units.cash(_exchange.state.balance_mcr.carrier), 24, UI.SEA)
	_rule(24, 152, 1232)
	draw_line(Vector2(995, 94), Vector2(995, 137), UI.EDGE)
	_label(1022, 105, 229, "TOTAL ESCROW", 13, UI.SUB)
	_label(1022, 134, 229, Units.cash(_exchange.totals().escrow_mcr), 24, UI.SUN)
	_sidebar()
	_card(882, 166, 374, 544)
	if _tab != "History":
		_card(360, 166, 504, 247, Color("0a1c2a"))
		_card(360, 430, 504, 280)
	match _tab:
		"Shipments":
			_route()
			_terms()
			_contract()
		"Market":
			_market()
			_terms()
			_order()
		"Workshop":
			_workshop()
			_job()
		"History":
			_receipts()
	_rule(24, 731, 1232)
	var hint := "Select the ship’s cargo or reserve from a warehouse. Only flight changes your berth."
	match _tab:
		"Market": hint = "Trade at the selected warehouse. A match changes local ownership without moving stock."
		"Workshop": hint = "Recipes reserve materials up front. Fly or advance the program clock to finish a batch."
		"History": hint = "Select a receipt to inspect the recorded transaction. Automatic events appear alongside commands."
	if _notice:
		_label(25, 772, 740 if _failure else 455, _notice, 16, UI.RED if _failure else UI.SEA)
		_right(488, 772, 767, _changes, 16, UI.SUB)
	else:
		_label(25, 772, 1030, hint, 16, UI.SUB)
		_right(1057, 772, 199, "T + %d s" % _exchange.state.clock_s, 16, UI.SEA)


func _sidebar() -> void:
	_card(24, 166, 316, 280)
	_label(44, 197, 197, "SELECTED VESSEL", 13, UI.SUB)
	var pod: Dictionary = _exchange.state.pods.get(_tag, {})
	var grams: int = _exchange.cargo_g(_tag)
	var free: int = _exchange.free_cargo_g(_tag)
	var live: bool = not pod.is_empty() and not pod.lost
	Art.capsule(self, Vector2(284, 218), UI.SUN if live else UI.SUB)
	if live:
		_label(44, 232, 198, "Petrel" if _tag.begins_with("air-") else _world.design().get("name", _tag), 23)
		var location: String = pod.port.capitalize() if pod.port else "In transit"
		_label(44, 260, 276, "%s   /   %s" % [_tag, location], 15, UI.SEA)
		_label(44, 303, 134, pod.cargo_id.capitalize() if grams else "Empty pod", 18)
		_right(180, 303, 140, Units.kg(grams), 19)
		_meter(44, 319, 276, free, grams)
		_label(44, 355, 136, Units.kg(free) + " free", 14, UI.SEA)
		_right(181, 355, 139, Units.kg(grams - free) + " held", 14, UI.SUN)
	else:
		_label(44, 232, 198, "No vessel" if not pod else "Pod lost", 23)
		_label(44, 286, 276, "Launch a payload from the yard", 16)
		_label(44, 312, 276, "to carry a shipment. You can", 16)
		_label(44, 338, 276, "still reserve stock and trade.", 16)
	_card(24, 463, 316, 247)
	_label(44, 493, 276, "CARRIER WAREHOUSE", 13, UI.SUB)
	_center(85, 533, 194, _port.capitalize() if _port else "No warehouse", 20)
	_center(85, 587, 194, _cargo.capitalize(), 18)
	_label(44, 627, 115, "Available", 15, UI.SUB)
	_right(157, 627, 163, Units.kg(_exchange.available_g(_port, _cargo, "carrier")), 18, UI.SEA)


func _route() -> void:
	var pod: Dictionary = _exchange.state.pods.get(_tag, {})
	var port := _port
	if not _buttons.Accept.disabled and pod.port == "":
		port = ""
	Art.route(self, port, _destination)
	_label(381, 195, 188, "LOCAL HANDOVER" if port == _destination else "FROM", 13, UI.SUB)
	_right(655, 195, 188, "DELIVER TO", 13, UI.SUB)
	_center(372, 362, 176, port.capitalize() if port else "In transit", 20)
	_center(703, 362, 103, _destination.capitalize(), 20, UI.SEA)
	_center(372, 389, 176, PORT_LABELS.get(port, "Selected vessel"), 14, UI.SUB)
	_center(678, 389, 152, PORT_LABELS.get(_destination, "Buyer"), 14, UI.SUB)


func _terms() -> void:
	var shipments := _tab == "Shipments"
	_label(381, 463, 218, "New shipment" if shipments else "Limit order", 21)
	_right(612, 463, 231, "T + %d s" % _exchange.state.clock_s, 15, UI.SUB)
	_label(381, 499, 140, "Quantity  /  kg", 15, UI.SUB)
	_label(535, 499, 135, "Price  /  cr per kg", 15, UI.SUB)
	_label(684, 499, 159, "Deadline  /  s", 15, UI.SUB)
	var price := Units.integer(_inputs.Price.text)
	var amount := Units.grams(_inputs.Quantity.text)
	if not shipments:
		_label(381, 595, 229, "Selected order value", 16, UI.SUB)
	var quote := Units.quote(amount, price)
	if shipments and _partial.button_pressed and quote != "—":
		quote = "Up to " + quote
	_right(608, 595, 235, quote, 21, UI.SUN)
	var detail := "Bids hold funds. Offers reserve the seller’s local stock."
	if shipments:
		detail = "Refill and unload use the same quantity in kg."
		var pod: Dictionary = _exchange.state.pods.get(_tag, {})
		if not pod or pod.lost:
			detail = "Reserve cargo now and load a vessel later."
		elif not pod.port:
			detail = "You can book cargo aboard while in transit."
		elif pod.port != _port or (_exchange.cargo_g(_tag) and pod.cargo_id != _cargo):
			detail = "Aboard %s at %s   /   Stock %s at %s" % [
				pod.cargo_id, pod.port.capitalize(), _cargo, _port.capitalize()]
	_label(381, 623, 462, detail, 15, UI.SUB)


func _row_value(y: int, label: String, value: String, color := UI.TEXT) -> void:
	_label(903, y, 142, label, 15, UI.SUB)
	_right(1049, y, 186, value, 16, color)


func _record_header(title: String, id: String, source: Dictionary) -> void:
	_label(903, 205, 244, title, 21)
	_rule(903, 234, 332)
	if id:
		_label(903, 262, 214, id, 15, UI.SUB)
		_right(1123, 262, 112, "%d / %d" % [source.keys().find(id) + 1, source.size()], 15, UI.SUB)


func _record_title(title: String, status: String) -> void:
	_label(903, 302, 209, title, 22)
	var color := UI.SUN if status in ["unpowered", "queued", "expired"] else UI.SEA
	_right(1117, 301, 118, status.to_upper(), 14, color)


func _deadline(seconds: int) -> String:
	return "No expiry" if seconds < 0 else "T + %d s" % seconds


func _contract() -> void:
	var state: Dictionary = _exchange.state
	_record_header("Shipments", _contract_id, state.contracts)
	if not _contract_id:
		_label(903, 282, 332, "First delivery", 23)
		var steps := [["Choose a source", "Use the pod or reserve local stock."],
			["Fly to the buyer", "Follow your vessel in Flight or Map."],
			["Deliver at the berth", "The buyer pays for the accepted kg."]]
		for i in steps.size():
			var y := 331 + i * 87
			draw_circle(Vector2(918, y - 5), 14, UI.EDGE)
			_center(904, y, 28, str(i + 1), 14, UI.SEA)
			_label(947, y, 286, steps[i][0], 17)
			_label(903, y + 32, 332, steps[i][1], 15, UI.SUB)
		_rule(903, 573, 332)
		_row_value(616, "Buyer", _destination.capitalize())
		_row_value(659, "Available cash", Units.cash(state.balance_mcr.get(_destination, 0)), UI.SUN)
		return
	var c: Dictionary = state.contracts[_contract_id]
	_record_title(c.cargo_id.capitalize(), c.status)
	var source: String = c.origin.capitalize() if c.origin else "In transit"
	_label(903, 334, 332, "%s   →   %s" % [source, c.destination.capitalize()], 17, UI.SEA)
	_row_value(374, "Delivered", "%s / %s" % [Units.decimal(c.delivered_g), Units.kg(c.grams)])
	_meter(903, 387, 332, c.delivered_g, c.grams)
	_row_value(430, "Buyer escrow", Units.cash(c.escrow_mcr), UI.SUN)
	_row_value(459, "Price", "%d cr/kg" % c.price_mcr_g)
	_row_value(488, "Deadline", _deadline(c.deadline_s))
	_row_value(517, "Custody", c.tag if c.tag else "Warehouse")
	if c.status == "open":
		var hint := "Enter kg or leave blank for all."
		if not c.tag:
			hint = "Load at %s with space for %s." % [source, Units.kg(c.remaining_g)]
		elif _buttons.Deliver.disabled:
			hint = "Berth %s at %s to deliver." % [c.tag, c.destination.capitalize()]
		elif not c.partial:
			hint = "Whole delivery required by these terms."
		_label(903, 562, 332, hint, 15, UI.SEA)
	else:
		_rule(903, 548, 332)
		_row_value(582, "Paid", Units.cash(c.delivered_g * c.price_mcr_g), UI.SEA)
		_row_value(614, "Undelivered", Units.kg(c.remaining_g))


func _market() -> void:
	_label(381, 196, 462, "TRADING AS", 13, UI.SUB)
	_center(428, 243, 368, _account.capitalize(), 21)
	_label(381, 292, 217, "Available cash", 15, UI.SUB)
	_right(621, 292, 222, "Owned at " + _port.capitalize(), 15, UI.SUB)
	_label(381, 321, 217, Units.cash(_exchange.state.balance_mcr[_account]), 20, UI.SEA)
	_right(621, 321, 222, Units.kg(_exchange.available_g(_port, _cargo, _account)), 20)
	_rule(381, 343, 462)
	var best := {}
	for item in _exchange.state.orders.values():
		if item.port != _port or item.cargo_id != _cargo or item.status != "open":
			continue
		var buy: bool = item.side == "buy"
		var prior: int = best.get(item.side, item.price_mcr_g)
		best[item.side] = maxi(prior, item.price_mcr_g) if buy else mini(prior, item.price_mcr_g)
	var bid := "%d cr/kg" % best.buy if best.has("buy") else "—"
	var ask := "%d cr/kg" % best.sell if best.has("sell") else "—"
	_label(381, 384, 218, "Best bid    " + bid, 16, UI.SEA)
	_right(603, 384, 240, "Best ask    " + ask, 16, UI.SUN)


func _order() -> void:
	var state: Dictionary = _exchange.state
	_record_header("Orders", _order_id, state.orders)
	if not _order_id:
		_label(903, 286, 332, "No orders yet", 22)
		_label(903, 338, 332, "Select a trading account and port.", 16, UI.SUB)
		_label(903, 370, 332, "Offer your stock, then switch to a", 16, UI.SUB)
		_label(903, 402, 332, "buyer and place a matching bid.", 16, UI.SUB)
		return
	var o: Dictionary = state.orders[_order_id]
	_record_title(o.side.capitalize() + "  /  " + o.cargo_id.capitalize(), o.status)
	_row_value(348, "Account", o.account.capitalize())
	_row_value(382, "Port", o.port.capitalize())
	_row_value(416, "Limit", "%d cr/kg" % o.price_mcr_g)
	_row_value(450, "Escrow", Units.cash(o.escrow_mcr), UI.SUN)
	_row_value(484, "Deadline", _deadline(o.deadline_s))
	_row_value(518, "Filled", "%s / %s" % [Units.decimal(o.grams - o.remaining_g), Units.kg(o.grams)])
	_meter(903, 535, 332, o.grams - o.remaining_g, o.grams)
	for i in range(state.fills.size() - 1, -1, -1):
		var fill: Dictionary = state.fills[i]
		if o.id in [fill.ask, fill.bid]:
			_label(903, 590, 332, "Last fill   ·   %s for %s" % [Units.kg(fill.grams), Units.cash(fill.paid_mcr)], 16, UI.SEA)
			break


func _recipe_text(values: Dictionary) -> String:
	var pieces := PackedStringArray()
	for id in values:
		pieces.append("%s %s" % [Units.kg(values[id]), id])
	return " + ".join(pieces)


func _workshop() -> void:
	_label(381, 196, 462, "RECIPE PER BATCH", 13, UI.SUB)
	_center(428, 243, 368, _recipe.capitalize() if _recipe else "No recipes", 21)
	if _recipe:
		var recipe: Dictionary = _recipe_book[_recipe]
		_label(381, 295, 89, "Inputs", 16, UI.SUB)
		_right(474, 295, 369, _recipe_text(recipe.input_g), 17)
		_label(381, 331, 89, "Outputs", 16, UI.SUB)
		_right(474, 331, 369, _recipe_text(recipe.output_g), 17, UI.SEA)
		_rule(381, 352, 462)
		_label(381, 387, 232, "%d W   ×   %d s" % [recipe.power_w, recipe.duration_s], 16, UI.SUB)
		_right(620, 387, 223, "%d J" % (recipe.power_w * recipe.duration_s), 19, UI.SUN)
	var store: Dictionary = _exchange.state.ports.get(_port, {})
	_label(381, 476, 144, "Batches", 16, UI.SUB)
	_right(538, 476, 305, "Feed available   " + Units.kg(_exchange.available_g(_port, "feed", "carrier")), 16, UI.SEA)
	_rule(381, 568, 462)
	_label(381, 603, 144, "Energy  /  J", 16, UI.SUB)
	_right(538, 603, 305, "Stored   %d J" % store.get("energy_j", 0), 16, UI.SUN)


func _job() -> void:
	var jobs: Dictionary = _exchange.state.jobs
	_record_header("Production", _job_id, jobs)
	if not _job_id:
		_label(903, 286, 332, "Workshop idle", 22)
		_label(903, 338, 332, "Queue a recipe at the selected port.", 16, UI.SUB)
		_label(903, 370, 332, "Work pauses when power runs out.", 16, UI.SUB)
		_label(903, 402, 332, "Add energy to resume the same job.", 16, UI.SUB)
		return
	var j: Dictionary = jobs[_job_id]
	_record_title(j.recipe.capitalize(), j.status)
	_row_value(353, "Workshop", j.port.capitalize())
	_row_value(391, "Batches done", "%d / %d" % [j.completed, j.completed + j.remaining])
	_meter(903, 408, 332, j.completed, j.completed + j.remaining)
	_row_value(459, "Batch energy", "%d / %d J" % [j.progress_j, j.batch_j])
	_meter(903, 477, 332, j.progress_j, j.batch_j, UI.SUN)
	_row_value(523, "Power draw", "%d W" % j.power_w)
	var hint := "Advance time in Flight or Map."
	if j.status == "unpowered":
		hint = "Add energy at %s to resume." % j.port.capitalize()
	elif j.status in ["complete", "cancelled"]:
		hint = "Finished output stays in this warehouse."
	_label(903, 585, 332, hint, 15, UI.SEA)


func _receipts() -> void:
	_card(360, 166, 504, 544)
	_label(381, 205, 207, "Ledger history", 21)
	_right(590, 204, 148, "Page %d of %d" % [_page + 1, maxi(1, ceili(float(_history.size()) / ROWS))], 15, UI.SUB)
	_label(903, 205, 332, "Receipt", 21)
	_rule(903, 234, 332)
	if _history.is_empty():
		_label(381, 290, 462, "No transactions recorded.", 17, UI.SUB)
		return
	var r: Dictionary = _history[_page * ROWS + _row]
	_label(903, 283, 332, r.kind.capitalize(), 23, UI.SEA)
	_row_value(328, "Reference", r.id)
	_row_value(362, "Recorded", "T + %d s" % r.time_s)
	var y := 396
	var lines := Receipts.details(_exchange, r)
	for title in lines:
		_row_value(y, title, lines[title])
		y += 34
	if r.has("revision"):
		_row_value(675, "Revision", str(r.revision), UI.SUB)

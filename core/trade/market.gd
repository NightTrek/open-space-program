extends "res://core/trade/stock.gd"
## Contracts reserve a physical shipment for a named buyer. Local limit
## orders exchange title at a port without moving stock to another planet.


func _contract(id: String, origin: String, tag: String, destination: String, cargo: String,
		grams: int, price: int, deadline: int, partial: bool, result: Dictionary) -> String:
	if not state.ports.has(destination) or price < 0 or deadline < -1:
		return "terms"
	if deadline >= 0 and deadline < state.clock_s:
		return "expired"
	var query := {"owner": CARRIER, "reservation": ""}
	if not tag.is_empty():
		if not state.pods.has(tag) or state.pods[tag].lost:
			return "pod"
		query.tag = tag
		origin = state.pods[tag].port
		cargo = state.pods[tag].cargo_id
		if grams == 0:
			grams = _grams(query)
	else:
		if not state.ports.has(origin):
			return "location"
		query.port = origin
		query.cargo_id = cargo
	var free := _grams(query)
	if partial:
		grams = mini(grams, free)
	if grams <= 0 or grams > free:
		return "stock"
	if price > state.balance_mcr[destination] / grams:
		return "funds"
	var escrow := grams * price
	_move(query, grams, {"reservation": id})
	state.balance_mcr[destination] -= escrow
	state.contracts[id] = {"id": id, "tag": tag, "origin": origin, "destination": destination,
		"cargo_id": cargo, "buyer": destination, "grams": grams, "remaining_g": grams, "delivered_g": 0,
		"price_mcr_g": price, "deadline_s": deadline, "partial": partial,
		"status": "open", "escrow_mcr": escrow}
	result.grams = grams
	result.escrow_mcr = escrow
	return ""


func _load(contract: String, tag: String, result: Dictionary) -> String:
	var c: Dictionary = state.contracts.get(contract, {})
	if c.is_empty() or c.status != "open" or not c.tag.is_empty():
		return "contract"
	if not state.pods.has(tag) or state.pods[tag].lost:
		return "pod"
	if state.pods[tag].port != c.origin:
		return "location"
	if not _can_load(tag, c.cargo_id, c.remaining_g):
		return "capacity"
	_move({"reservation": contract}, c.remaining_g, {"port": "", "tag": tag})
	c.tag = tag
	state.pods[tag].cargo_id = c.cargo_id
	result.grams = c.remaining_g
	return ""


func _deliver(contract: String, grams: int, result: Dictionary) -> String:
	var c: Dictionary = state.contracts.get(contract, {})
	if c.is_empty() or c.status != "open" or c.tag.is_empty():
		return "contract"
	if state.pods[c.tag].port != c.destination:
		return "location"
	if grams < 0 or grams > c.remaining_g:
		return "quantity"
	if grams == 0:
		grams = c.remaining_g
	var accepted := mini(grams, room_g(c.destination, c.cargo_id))
	if accepted == 0 or (not c.partial and accepted != c.remaining_g):
		return "capacity"
	_move({"reservation": contract}, accepted,
		{"owner": c.buyer, "reservation": "", "tag": "", "port": c.destination})
	var paid: int = accepted * c.price_mcr_g
	c.delivered_g += accepted
	c.remaining_g -= accepted
	c.escrow_mcr -= paid
	state.balance_mcr[CARRIER] += paid
	if c.remaining_g == 0:
		c.status = "delivered"
	result.contract_id = contract
	result.tag = c.tag
	result.cargo_id = c.cargo_id
	result.destination = c.destination
	result.grams = accepted
	result.paid_mcr = paid
	result.escrow_mcr = c.escrow_mcr
	return ""


func _close(item: Dictionary, status: String) -> void:
	if item.escrow_mcr > 0:
		state.balance_mcr[item.buyer] += item.escrow_mcr
		item.escrow_mcr = 0
	var query := {"reservation": item.id}
	_move(query, _grams(query), {"reservation": ""})
	item.status = status


func _cancel(id: String, result: Dictionary) -> String:
	var item: Dictionary = state.contracts.get(id, state.orders.get(id, {}))
	if item.is_empty() or item.status != "open":
		return "closed"
	result.refund_mcr = item.escrow_mcr
	_close(item, "cancelled")
	return ""


func _lose(tag: String, result: Dictionary) -> String:
	if not state.pods.has(tag) or state.pods[tag].lost:
		return "pod"
	for item in state.contracts.values():
		if item.tag == tag and item.status == "open":
			_close(item, "lost")
	result.tag = tag
	result.cargo_id = state.pods[tag].cargo_id
	result.grams = cargo_g(tag)
	_move({"tag": tag}, result.grams, {}, true)
	state.lost_g += result.grams
	state.pods[tag].lost = true
	state.pods[tag].port = ""
	return ""


static func _older(a: Dictionary, b: Dictionary) -> bool:
	return a.time_s < b.time_s or (a.time_s == b.time_s and a.id < b.id)


static func _priority(a: Dictionary, b: Dictionary) -> bool:
	if a.price_mcr_g == b.price_mcr_g:
		return _older(a, b)
	return a.price_mcr_g > b.price_mcr_g if a.side == "buy" else a.price_mcr_g < b.price_mcr_g


func _fill(bid: Dictionary, ask: Dictionary) -> Dictionary:
	var price: int = bid.price_mcr_g if _older(bid, ask) else ask.price_mcr_g
	var grams := mini(bid.remaining_g, ask.remaining_g)
	var paid := grams * price
	var debited: int = grams * bid.price_mcr_g
	_move({"reservation": ask.id}, grams, {"owner": bid.account, "reservation": ""})
	bid.escrow_mcr -= debited
	state.balance_mcr[bid.account] += debited - paid
	state.balance_mcr[ask.account] += paid
	for item in [bid, ask]:
		item.remaining_g -= grams
		if item.remaining_g == 0:
			item.status = "filled"
	var fill := {"bid": bid.id, "ask": ask.id, "grams": grams, "paid_mcr": paid,
		"price_mcr_g": price, "port": bid.port, "cargo_id": bid.cargo_id, "time_s": state.clock_s}
	state.fills.append(fill)
	return fill


func _order(id: String, side: String, port: String, account: String, cargo: String,
		grams: int, price: int, deadline: int, result: Dictionary) -> String:
	if not state.ports.has(port) or not state.balance_mcr.has(account) or cargo.is_empty():
		return "location"
	if side not in ["buy", "sell"] or price < 0 or grams <= 0 or deadline < -1:
		return "terms"
	if deadline >= 0 and deadline < state.clock_s:
		return "expired"
	var escrow := 0
	if side == "buy":
		if price > state.balance_mcr[account] / grams:
			return "funds"
		escrow = grams * price
		state.balance_mcr[account] -= escrow
	else:
		if available_g(port, cargo, account) < grams:
			return "stock"
		_move({"owner": account, "port": port, "cargo_id": cargo, "reservation": ""},
			grams, {"reservation": id})
	var incoming := {"id": id, "time_s": state.clock_s, "deadline_s": deadline, "port": port,
		"cargo_id": cargo, "account": account, "buyer": account if side == "buy" else "",
		"side": side, "price_mcr_g": price, "remaining_g": grams, "grams": grams,
		"escrow_mcr": escrow, "status": "open"}
	state.orders[id] = incoming
	var opposing := []
	for other in state.orders.values():
		if other.side != side and other.status == "open" and other.port == port and other.cargo_id == cargo:
			opposing.append(other)
	opposing.sort_custom(_priority)
	result.fills = []
	for other in opposing:
		var bid: Dictionary = incoming if side == "buy" else other
		var ask: Dictionary = incoming if side == "sell" else other
		if incoming.remaining_g == 0 or bid.price_mcr_g < ask.price_mcr_g:
			break
		result.fills.append(_fill(bid, ask))
	result.escrow_mcr = incoming.escrow_mcr
	return ""

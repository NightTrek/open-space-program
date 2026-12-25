extends RefCounted
## Trip state machine. Exchange receipts own all financial facts. Flight
## commands affect the actual model and never set its pose or inventories.
const Terms = preload("res://core/service/terms.gd")
const Ports = preload("res://core/service/ports.gd")
const Exchange = preload("res://core/trade/exchange.gd")
var state := Terms.initial()
var reason := ""


func _event(line: String, kind: String, run := {}, detail := "", receipt := "") -> void:
	state.events.append({"seq": state.events.size() + 1, "time_s": state.clock_s,
		"line": line, "run": run.get("id", ""), "kind": kind, "detail": detail, "receipt": receipt})


func _issue(run: Dictionary, text: String) -> void:
	if run.issue != text:
		run.issue = text
		if not text.is_empty():
			_event(run.line, "attention", run, text)


func _phase(run: Dictionary, status: String, receipt := "") -> void:
	if run.status != status:
		run.issue = ""
		run.status = status
		_event(run.line, status, run, "", receipt)


func controller(tag: String) -> String:
	for id in state.active:
		var r: Dictionary = state.runs[id]
		if r.controlling and r.tag == tag:
			return r.line
	return ""


func _release(world, r: Dictionary, manual := false) -> void:
	if not r.controlling:
		return
	Ports.stop(Ports.describe(world, r.tag), r, manual)
	r.controlling = false
	r.goal = ""
	r.poll_s = -1


func _finish(world, r: Dictionary, status: String) -> void:
	_release(world, r)
	var line: Dictionary = state.routes[r.line]
	if status == "missed":
		line.missed += 1
	elif status == "expired":
		line.expired += 1
	state.active.erase(r.id)
	_phase(r, status)


func _takeover(world, line: Dictionary, manual := true) -> void:
	line.terms.delegate = false
	for id in state.active.duplicate():
		var r: Dictionary = state.runs[id]
		if r.line != line.id:
			continue
		r.terms.delegate = false
		_release(world, r, manual)
		if r.status in ["returning", "turnaround"]:
			_finish(world, r, "delivered")
	_event(line.id, "manual")


func _record(r: Dictionary, sale: Dictionary) -> void:
	var line: Dictionary = state.routes[r.line]
	var paid: int = sale.price_mcr_g * sale.delivered_g
	var refund: int = sale.grams * sale.price_mcr_g - sale.escrow_mcr - paid
	var updates := {"delivered_g": sale.delivered_g, "paid_mcr": paid,
		"held_mcr": sale.escrow_mcr, "refunded_mcr": refund}
	for key in updates:
		line[key] += updates[key] - r[key]
		r[key] = updates[key]
	r.grams = sale.grams


func _cancel(world, r: Dictionary, terminal: String) -> bool:
	if not r.contract.is_empty():
		var sale: Dictionary = world.exchange.state.contracts[r.contract]
		if sale.status == "delivered":
			_finish(world, r, "delivered")
			return true
		if sale.status == "open":
			var receipt: Dictionary = world.trade("cancel", [r.contract])
			if not receipt.ok:
				_issue(r, receipt.reason)
				return false
			_record(r, sale)
			_event(r.line, "release", r, "", receipt.id)
		elif sale.status in ["expired", "lost", "cancelled"]:
			_record(r, sale)
			terminal = sale.status
	_finish(world, r, terminal)
	return true


func _reserve(world, r: Dictionary, place: Dictionary) -> bool:
	var x = world.exchange
	var t: Dictionary = r.terms
	var line: Dictionary = state.routes[r.line]
	var onboard: int = x.free_cargo_g(r.tag)
	var use_pod: bool = Ports.at(place, t.origin) and onboard > 0 and (
		x.state.pods[r.tag].cargo_id == t.cargo_id and (onboard >= t.grams or t.partial))
	var quantity: int = t.grams
	if t.partial:
		quantity = mini(quantity, onboard if use_pod else x.available_g(t.origin, t.cargo_id, Exchange.CARRIER))
	if quantity <= 0:
		_issue(r, "stock")
		return false
	# The line's spending envelope can be replenished while an unfunded
	# request waits. Existing escrow, price and cargo quotes stay unchanged.
	var budget: int = line.terms.budget_mcr
	if budget >= 0 and t.price_mcr_g > 0:
		var left: int = maxi(0, budget - line.held_mcr - line.paid_mcr)
		@warning_ignore("integer_division")
		var funded: int = left / t.price_mcr_g
		if funded == 0 or (not t.partial and funded < quantity):
			_issue(r, "budget")
			return false
		quantity = mini(quantity, funded)
	var deadline := Terms.plus(r.due_s, t.deadline_s)
	var receipt: Dictionary
	if use_pod:
		receipt = world.trade("accept", [r.tag, t.destination, t.price_mcr_g, deadline, t.partial, quantity])
	else:
		receipt = world.trade("reserve", [t.origin, t.destination, t.cargo_id, quantity,
			t.price_mcr_g, deadline, t.partial])
	if not receipt.ok:
		_issue(r, receipt.reason)
		return false
	r.contract = receipt.id
	_record(r, x.state.contracts[r.contract])
	_phase(r, "loaded" if use_pod else "reserved", receipt.id)
	return true


func _load(world, r: Dictionary, place: Dictionary) -> bool:
	if not Ports.at(place, r.terms.origin):
		_issue(r, "origin")
		return false
	var receipt: Dictionary = world.trade("load", [r.contract, r.tag])
	if not receipt.ok:
		_issue(r, receipt.reason)
		return false
	_phase(r, "loaded", receipt.id)
	return true


func _start(world, r: Dictionary, place: Dictionary, returning := false) -> bool:
	var t: Dictionary = r.terms
	if not returning and not controller(r.tag).is_empty():
		_issue(r, "in_use")
		return false
	var source: String = t.destination if returning else t.origin
	var goal: String = t.origin if returning else t.destination
	if not Ports.at(place, source):
		_issue(r, "origin")
		return false
	var original: bool = place.model.state.auto_secure
	var failure := Ports.launch(place, goal)
	if not failure.is_empty():
		_issue(r, failure)
		return false
	if not returning:
		r.auto_secure = original
		r.departed_s = state.clock_s
		r.fuel_start_kg = place.model.state.fuel_kg
	r.controlling = true
	r.goal = goal
	r.poll_s = Terms.plus(state.clock_s, t.report_s)
	_phase(r, "returning" if returning else "outbound")
	return true


func _paid(world, r: Dictionary) -> void:
	if r.status in ["turnaround", "returning"]:
		return
	var line: Dictionary = state.routes[r.line]
	line.delivered += 1
	if r.arrival_s < 0:
		r.arrival_s = state.clock_s
	if r.controlling:
		r.return_s = Terms.plus(state.clock_s, r.terms.turnaround_s)
		r.poll_s = r.return_s
		if r.return_s >= 0:
			_phase(r, "turnaround")
			return
	_finish(world, r, "delivered")


func _land(world, r: Dictionary, place: Dictionary) -> void:
	var target: String = r.terms.destination
	if not Ports.at(place, target):
		if not place.port.is_empty() and place.port != r.terms.origin:
			_issue(r, "diverted")
		return
	if r.controlling and not place.model.state.secured:
		return
	if r.arrival_s < 0:
		r.arrival_s = state.clock_s
		_event(r.line, "arrived", r, target)
	var receipt: Dictionary = world.trade("deliver", [r.contract, 0])
	if not receipt.ok:
		_phase(r, "holding")
		_issue(r, receipt.reason)
		return
	var sale: Dictionary = world.exchange.state.contracts[r.contract]
	_record(r, sale)
	_event(r.line, "payment", r, "", receipt.id)
	if sale.status == "delivered":
		_paid(world, r)
	else:
		_phase(r, "holding")
		_issue(r, "capacity")


func _observe(world, r: Dictionary, place: Dictionary) -> bool:
	if not r.contract.is_empty():
		var c: Dictionary = world.exchange.state.contracts[r.contract]
		if c.tag != "" and c.tag != r.tag:
			# A human loaded this reserved order into another real carrier.
			_release(world, r)
			r.tag = c.tag
			r.terms.delegate = false
			_event(r.line, "reassigned", r, c.tag)
		if c.delivered_g != r.delivered_g:
			_event(r.line, "settled", r, c.status)
		_record(r, c)
		if c.status == "delivered":
			_paid(world, r)
		elif c.status != "open":
			_finish(world, r, c.status)
		elif c.tag != "" and r.status == "reserved":
			_phase(r, "loaded")
		if r.status in Terms.CLOSED:
			return false
	if r.controlling:
		if not Ports.guiding(place, r.goal):
			_takeover(world, state.routes[r.line], false)
			return false
		var final_check: bool = r.status == "outbound" and state.clock_s == Terms.plus(r.due_s, r.terms.deadline_s)
		if state.clock_s < r.poll_s and not final_check:
			return false
		r.fuel_used_kg = maxf(0.0, r.fuel_start_kg - place.model.state.fuel_kg)
		# A secured hold has no motion to sample. Storage changes are
		# observed on host sync or the next explicit calendar event.
		r.poll_s = -1 if r.status == "holding" else Terms.plus(state.clock_s, r.terms.report_s)
		if place.model.state.secured and not Ports.at(place, r.goal):
			_takeover(world, state.routes[r.line], false)
			_issue(r, "diverted")
			return false
	return true


func _return(world, r: Dictionary, place: Dictionary) -> void:
	if r.status == "turnaround" and state.clock_s >= r.return_s:
		if not _start(world, r, place, true):
			# Payment already settled. Keep the aircraft in place and surface
			# why it needs the operator, without re-opening the sale.
			var why: String = r.issue
			_finish(world, r, "delivered")
			_issue(r, why)
	elif r.status == "returning" and place.model.state.secured and Ports.at(place, r.terms.origin):
		r.home_s = state.clock_s
		_event(r.line, "home", r, place.port)
		_finish(world, r, "delivered")


func _dispatch(world, r: Dictionary) -> void:
	var place := Ports.describe(world, r.tag)
	var original: String = r.tag
	if not _observe(world, r, place):
		return
	if original != r.tag:
		place = Ports.describe(world, r.tag)
	if r.status in ["turnaround", "returning"]:
		_return(world, r, place)
		return
	if place.is_empty() or place.lost:
		_cancel(world, r, "lost")
		return
	var t: Dictionary = r.terms
	if r.status in ["waiting", "reserved", "loaded"] and (
			state.clock_s > Terms.plus(r.due_s, t.window_s) or state.clock_s > Terms.plus(r.due_s, t.deadline_s)):
		_cancel(world, r, "missed")
		return
	if r.status == "waiting" and not _reserve(world, r, place):
		return
	if state.clock_s < r.due_s:
		return
	if not place.confirmed:
		_issue(r, "location")
		return
	if r.status == "reserved" and not _load(world, r, place):
		return
	if r.status == "loaded":
		if place.port != t.origin or t.origin == t.destination:
			r.departed_s = state.clock_s
			_phase(r, "outbound")
		elif t.delegate:
			_start(world, r, place)
			return
		else:
			_issue(r, "manual")
			return
	if r.status in ["outbound", "holding"]:
		_land(world, r, place)
		if r.status == "turnaround" and r.return_s <= state.clock_s:
			_return(world, r, place)
		elif r.status == "holding" and r.controlling:
			r.poll_s = -1

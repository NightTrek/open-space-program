extends RefCounted
## A line describes future demand. Each dispatched trip owns a detached
## copy, so changing a timetable cannot re-price a buyer's outstanding order.
const Ports = preload("res://core/service/ports.gd")
const Exchange = preload("res://core/trade/exchange.gd")
const VERSION := "vela-service/1"
const OPEN := ["waiting", "reserved", "loaded", "outbound", "holding", "turnaround", "returning"]
const CLOSED := ["delivered", "missed", "expired", "cancelled", "lost"]
const AMOUNTS := ["held_mcr", "paid_mcr", "refunded_mcr", "delivered_g"]


static func initial() -> Dictionary:
	return {"clock_s": 0, "routes": {}, "runs": {}, "active": [], "events": []}


static func form(world, tag := "") -> Dictionary:
	var place := Ports.describe(world, tag)
	var aircraft: bool = place.get("kind") == "aircraft"
	var origin: String = place.get("port", "")
	if origin.is_empty():
		origin = "cairn"
	var destination := ("cairn" if origin == "shoal" else "shoal") if aircraft else (
		"cairn" if origin == "loom" else "loom")
	return {"name": "Island supply" if aircraft else "Orbit supply", "tag": tag,
		"origin": origin, "destination": destination, "cargo_id": "filters",
		"grams": 100000 if aircraft else 200000, "price_mcr_g": 3,
		"first_s": ceili(world.clock_s) + 60, "period_s": 86400, "lead_s": 60,
		"window_s": 600, "deadline_s": 3600 if aircraft else 86400, "turnaround_s": 60,
		"report_s": 30, "budget_mcr": -1, "partial": true, "delegate": false}


static func line(id: String, terms: Dictionary) -> Dictionary:
	return {"id": id, "terms": terms.duplicate(), "enabled": true, "next_s": terms.first_s,
		"last_s": -1, "held_mcr": 0, "paid_mcr": 0, "refunded_mcr": 0,
		"delivered_g": 0, "delivered": 0, "missed": 0, "expired": 0}


static func trip(id: String, record: Dictionary) -> Dictionary:
	return {"id": id, "line": record.id, "terms": record.terms.duplicate(), "due_s": record.next_s,
		"status": "waiting", "issue": "", "contract": "", "tag": record.terms.tag,
		"controlling": false, "goal": "", "auto_secure": false,
		"poll_s": -1, "departed_s": -1, "arrival_s": -1, "return_s": -1, "home_s": -1,
		"grams": 0, "held_mcr": 0, "paid_mcr": 0, "refunded_mcr": 0, "delivered_g": 0,
		"fuel_start_kg": 0.0, "fuel_used_kg": 0.0}


static func plus(a: int, b: int) -> int:
	return a + b if a >= 0 and b >= 0 and a <= Exchange.INT_MAX - b else -1


static func available_at(first: int, interval: int, epoch: int) -> int:
	if first >= epoch or first < 0:
		return first
	var modulus := (epoch - first) % interval
	return epoch if modulus == 0 else plus(epoch, interval - modulus)


static func problem(world, t: Dictionary) -> String:
	var fields := form(world)
	if t.size() != fields.size() or not t.has_all(fields.keys()):
		return "Check the service fields."
	for key in ["name", "tag", "origin", "destination", "cargo_id"]:
		if not t[key] is String or t[key].strip_edges().is_empty():
			return "Supply a name, vehicle, two ports and a commodity."
	for key in ["grams", "price_mcr_g", "first_s", "period_s", "lead_s", "window_s",
			"deadline_s", "turnaround_s", "report_s", "budget_mcr"]:
		if not t[key] is int or t[key] < (-1 if key == "budget_mcr" else 0):
			return "Use nonnegative whole seconds, grams and milli-credits."
	if t.grams == 0 or t.period_s == 0 or t.report_s == 0:
		return "Choose a positive amount, repeat period and reporting interval."
	if plus(t.first_s, maxi(t.window_s, t.deadline_s)) < 0:
		return "The dispatch calendar exceeds the integer clock."
	if not t.partial is bool or not t.delegate is bool:
		return "Choose whether to split loads and delegate guidance."
	if not world.exchange.state.ports.has_all([t.origin, t.destination]):
		return "Select two known warehouse locations."
	var place := Ports.describe(world, t.tag)
	if place.is_empty():
		return "Select an existing carrier."
	if t.delegate and (Ports.deck(place, t.origin) < 0 or Ports.deck(place, t.destination) < 0):
		return "Delegated flight needs two decks known to this aircraft. Manual service remains available."
	return ""

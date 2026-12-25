extends RefCounted
## One service account. Freight ownership, escrow and receipts belong to the
## Exchange. A sponsor underwrites flight evidence independently of that sale.
const Terms = preload("res://core/campaign/terms.gd")
const Paths = preload("res://core/routes/paths.gd")

var _pickup := ""
var state := {
	"started": false, "enrolled": false, "clock_s": 0.0, "log_count": 0, "revision": 0,
	"capital_mcr": 0, "cash_mcr": 0, "debt_mcr": 0, "committed_mcr": 0, "spent_mcr": 0,
	"escrow_mcr": 0, "earned_mcr": 0, "rebates_mcr": 0,
	"orders": {}, "jobs": {}, "assets": {}, "milestones": {}, "journal": [],
}


static func reject(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "id": ""}


static func _ok(id: String, reason: String, duplicate := false) -> Dictionary:
	return {"ok": true, "reason": reason, "id": id, "duplicate": duplicate}


func _note(time: float, kind: String, id: String, title: String, change: int,
		ship := "", details := {}) -> void:
	state.cash_mcr += change
	state.journal.append({"serial": state.journal.size() + 1, "epoch_s": time, "kind": kind, "id": id,
		"title": title, "change_mcr": change, "after_mcr": state.cash_mcr, "debt_mcr": state.debt_mcr,
		"committed_mcr": state.committed_mcr, "escrow_mcr": state.escrow_mcr, "ship": ship,
		"details": details.duplicate(true)})


func _incoming(amount: int) -> bool:
	# Leave room for every funded offer and refundable procurement commitment
	# even if all are settled in one tick. No currency is stored as a float.
	return Terms.fits(state.capital_mcr + state.debt_mcr + state.earned_mcr \
		+ state.escrow_mcr + state.rebates_mcr, amount)


func _outgoing(amount: int) -> bool:
	return Terms.fits(state.spent_mcr + state.committed_mcr, amount)


func _finance(kind: String, amount: int) -> Dictionary:
	if kind == "start":
		if state.started or amount < 0:
			return reject("Choose an opening balance for a new account.")
		state.started = true
		state.enrolled = true
		state.capital_mcr = amount
		_note(state.clock_s, "start", "account", "Opening capital", amount)
		return _ok("account", "Service account opened. Future builds are costed.")
	if amount <= 0:
		return reject("Enter a positive amount in credits.")
	if kind == "loan":
		if not _incoming(amount):
			return reject("This amount cannot fit in the integer account.")
		state.debt_mcr += amount
		_note(state.clock_s, "loan", "credit", "Bridge credit drawn", amount)
		return _ok("credit", "Credit drawn. Principal remains payable.")
	if amount > state.debt_mcr:
		return reject("Repayment exceeds outstanding principal.")
	if amount > state.cash_mcr:
		return reject("Repay from positive operating cash.")
	state.debt_mcr -= amount
	_note(state.clock_s, "repay", "credit", "Principal repaid", -amount)
	return _ok("credit", "Repayment recorded.")


func _order(design: Dictionary, ready_s: float) -> Dictionary:
	var price := Terms.quote(design)
	if price.is_empty():
		return reject("Prepare a design with a stage in the shipyard.")
	# Validate against the same binary64 rounding interval used by flight
	# handoffs. Retain the agreed instant, since adding the lead time to a
	# JSON-restored issue epoch can yield a different last bit.
	var calculated: float = state.clock_s + price.lead_s
	if not Paths.reached(minf(ready_s, calculated), maxf(ready_s, calculated)):
		return reject("The scheduled completion disagrees with the yard quote.")
	if not _outgoing(price.standard_mcr):
		return reject("The cost cannot fit in the integer account.")
	var id := "build/%d" % (state.orders.size() + 1)
	var order := {"id": id, "design": design.duplicate(true), "cost_mcr": price.standard_mcr,
		"ready_s": ready_s, "status": "building", "ship": ""}
	state.orders[id] = order
	state.committed_mcr += order.cost_mcr
	_note(state.clock_s, "order", id, "Reserved • " + design.name, -order.cost_mcr, "", order)
	return _ok(id, "Planned build reserved. The design is frozen.")


func _cancel_order(id: String) -> Dictionary:
	var order: Dictionary = state.orders.get(id, {})
	if order.is_empty() or order.status not in ["building", "ready"]:
		return reject("No open build with this reference.")
	order.status = "cancelled"
	state.committed_mcr -= order.cost_mcr
	_note(state.clock_s, "cancel_order", id, "Build reservation released", order.cost_mcr)
	return _ok(id, "The yard kept its materials and returned the reservation.")


func _ready_order(design: Dictionary) -> Dictionary:
	if _pickup:
		var picked: Dictionary = state.orders[_pickup]
		if picked.status == "ready" and Terms.same(design, picked.design):
			return picked
		return {}
	if not state.enrolled:
		return {}
	for item in state.orders.values():
		if item.status == "ready" and Terms.same(design, item.design):
			return item
	return {}


func _register(world, index: int, time: float, adopt: bool, lander_installed := false) -> Dictionary:
	var tag := Terms.tag(index)
	if state.assets.has(tag):
		return _ok(tag, "Vessel already costed.", true)
	var design: Dictionary = world.plans[index]
	var quote := Terms.quote(design)
	var order := {} if adopt else _ready_order(design)
	if order.is_empty() and not adopt and not state.enrolled:
		_note(time, "independent", tag, "Independent • " + design.name, 0, tag)
		return _ok(tag, "Independent vessel.", true)
	var retrofit := Terms.lander(world.sorties[index]) if lander_installed else 0
	if quote.is_empty() or not Terms.fits(quote.instant_mcr, retrofit):
		return reject("Cannot represent this vessel's cost.")
	var bill: int = quote.instant_mcr + retrofit
	var cost := bill
	var source := "adopt" if adopt else "assembly"
	if order:
		source = "collect"
		cost = order.cost_mcr
		state.committed_mcr -= cost
		order.status = "collected"
		order.ship = tag
		bill = 0
	elif not _outgoing(cost):
		return reject("The invoice exceeds the integer account.")
	state.spent_mcr += cost
	var prior := ""
	if adopt:
		# A flight already in orbit can prospectively earn a safe return.
		# Enrollment does not award the old orbital insertion or touchdown.
		for i in range(state.log_count - 1, -1, -1):
			var row: Dictionary = world.logbook[i]
			if row.ship != index:
				continue
			if row.event in ["Landed", "Crashed"]:
				break
			if row.event == "Orbit":
				prior = "log/%d" % (i + 1)
				break
	state.assets[tag] = {"index": index, "tag": tag, "name": design.name, "since_s": time,
		"cost_mcr": cost, "lander": lander_installed, "orbit": prior, "recovered": false,
		"landing": "", "inspection": {}}
	var details := {"design": Terms.blueprint(design), "lander_mcr": retrofit, "cost_mcr": cost, "order": order.get("id", "")}
	var label := "Adopted" if adopt else ("Collected" if order else "Assembled")
	_note(time, source, tag, label + " • " + design.name, -bill, tag, details)
	return _ok(tag, label + " " + design.name + ".")


func _provision(world, index: int, time: float) -> bool:
	var tag := Terms.tag(index)
	if not state.assets.has(tag):
		return true
	var asset: Dictionary = state.assets[tag]
	var price := Terms.lander(world.sorties[index])
	if asset.lander or world.sorties[index].route.state.lander.is_empty() or not _outgoing(price):
		return false
	asset.lander = true
	asset.cost_mcr += price
	state.spent_mcr += price
	_note(time, "lander", tag, "Lander and propellant", -price, tag, {"cost_mcr": price})
	return true


func _book(topic: String, index: int, deadline: float) -> Dictionary:
	var tag := Terms.tag(index)
	if not Terms.TOPICS.has(topic):
		return reject("Select an offer.")
	if not state.assets.has(tag):
		return reject("Choose a funded vessel or enroll this one at cost.")
	if deadline != -1.0 and deadline < state.clock_s:
		return reject("Set a deadline at or after the current time.")
	for job in state.jobs.values():
		if job.status == "open" and job.topic == topic and job.ship == tag:
			return _ok(job.id, "This offer is already bound to that flight.", true)
	var terms: Dictionary = Terms.TOPICS[topic]
	if not _incoming(terms.award_mcr):
		return reject("The award would overflow this account.")
	var id := "service/%d" % (state.jobs.size() + 1)
	var job := {"id": id, "topic": topic, "ship": tag, "status": "open", "accepted_s": state.clock_s,
		"deadline_s": deadline, "award_mcr": terms.award_mcr, "issuer": terms.issuer,
		"escrow_mcr": terms.award_mcr, "settled_s": -1.0, "settlement": "", "evidence": {},
		"reason": terms.proof, "log_count": state.log_count, "revision": state.revision}
	state.escrow_mcr += terms.award_mcr
	state.jobs[id] = job
	_note(state.clock_s, "book", id, "Booked • " + terms.title, 0, tag, job)
	return _ok(id, "Sponsor reserved " + Terms.credits(terms.award_mcr) + " cr for " + tag + ".")


func _close(job: Dictionary, status: String, time: float, reason: String, proof := {}) -> void:
	var paid: int = job.escrow_mcr if status == "paid" else 0
	state.earned_mcr += paid
	state.escrow_mcr -= job.escrow_mcr
	job.escrow_mcr = 0
	job.settled_s = time
	job.settlement = "close/" + job.id
	job.status = status
	job.reason = reason
	job.evidence = proof.duplicate(true)
	var title := status.capitalize() + " • " + String(Terms.TOPICS[job.topic].title)
	_note(time, status, job.settlement, title, paid, job.ship, job)


func _cancel(id: String) -> Dictionary:
	var job: Dictionary = state.jobs.get(id, {})
	if job.is_empty() or job.status != "open":
		return reject("Only an active service can be cancelled.")
	_close(job, "cancelled", state.clock_s, "Released at the operator’s request.")
	return _ok(id, "Reservation returned to the sponsor.")


func _inspect_hull(index: int, impact: float) -> Dictionary:
	var tag := Terms.tag(index)
	var asset: Dictionary = state.assets.get(tag, {})
	if asset.is_empty() or asset.landing.is_empty() or impact < 0.0:
		return reject("Inspect a funded capsule after an orbital return.")
	if asset.recovered:
		return _ok(tag, "The hull warranty was already claimed.", true)
	var receipt := Terms.inspection(impact)
	if not _incoming(receipt.rebate_mcr):
		return reject("Insufficient numeric range for this rebate.")
	receipt.merge({"source": asset.landing, "impact_mps": impact})
	asset.recovered = true
	asset.inspection = receipt.duplicate()
	state.rebates_mcr += receipt.rebate_mcr
	_note(state.clock_s, "inspect", asset.landing, "Capsule warranty inspected", receipt.rebate_mcr, tag, receipt)
	return _ok(tag, "Inspection complete. The vessel remains on deck.")


func _act(world, kind: String, args: Array) -> Dictionary:
	if not state.started and kind != "start":
		return reject("Open a service account first.")
	match kind:
		"start", "loan", "repay":
			if args.size() == 1 and args[0] is int:
				return _finance(kind, args[0])
		"enrollment":
			if args.size() == 1 and args[0] is bool:
				if state.enrolled == args[0]:
					return _ok("enrollment", "Enrollment unchanged.", true)
				state.enrolled = args[0]
				var title := "Auto enrollment on" if args[0] else "Auto enrollment off"
				_note(state.clock_s, kind, "enrollment", title, 0)
				return _ok("enrollment", title + ". Existing services continue.")
		"order":
			if args.size() == 2 and args[0] is Dictionary and Terms.number(args[1]):
				return _order(args[0], args[1])
		"cancel_order", "cancel":
			if args.size() == 1 and args[0] is String:
				return _cancel_order(args[0]) if kind == "cancel_order" else _cancel(args[0])
		"adopt":
			if args.size() == 1 and _vessel(world, args[0]):
				var fitted := false
				for i in state.log_count:
					if world.logbook[i].ship == args[0] and world.logbook[i].event.begins_with("Lander fitted"):
						fitted = true
				return _register(world, args[0], state.clock_s, true, fitted)
		"book":
			if args.size() == 3 and args[0] is String and _vessel(world, args[1]) and Terms.number(args[2]):
				return _book(args[0], args[1], args[2])
		"inspect":
			if args.size() == 2 and _vessel(world, args[0]) and Terms.number(args[1]):
				return _inspect_hull(args[0], args[1])
	return reject("Check the service reference, units and vessel.")


func _vessel(world, index: Variant) -> bool:
	if not index is int or index < 0 or index >= world.ships.size():
		return false
	var bind: Dictionary = world.exchange.state.receipts.get("bind/" + Terms.tag(index), {})
	return not bind.is_empty() and bind.revision <= state.revision and bind.time_s <= floori(state.clock_s)

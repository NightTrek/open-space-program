extends RefCounted
## Reconcile a detached schedule with the already-restored authoritative
## exchange. Saved numbers use the same lossless integer coding as the ledger.
const Exchange = preload("res://core/trade/exchange.gd")
const Ports = preload("res://core/service/ports.gd")
const Terms = preload("res://core/service/terms.gd")


static func _shape(value: Variant, sample: Dictionary) -> bool:
	if not value is Dictionary or value.size() != sample.size():
		return false
	for key in sample:
		var v = value.get(key)
		if sample[key] is float:
			if not (v is float or v is int) or not is_finite(v) or v < 0.0:
				return false
		elif typeof(v) != typeof(sample[key]):
			return false
	return true


static func _match(r: Dictionary, x) -> bool:
	if r.contract.is_empty():
		return r.grams == 0 and r.status in ["waiting", "missed", "lost", "cancelled"] and (
			r.delivered_g == 0 and r.held_mcr == 0 and r.refunded_mcr == 0 and r.paid_mcr == 0)
	var c: Dictionary = x.state.contracts.get(r.contract, {})
	if c.is_empty():
		return false
	var t: Dictionary = r.terms
	if c.grams != r.grams or c.grams > t.grams or c.partial != t.partial or c.origin != t.origin:
		return false
	if c.destination != t.destination or c.cargo_id != t.cargo_id or c.price_mcr_g != t.price_mcr_g:
		return false
	if c.deadline_s != Terms.plus(r.due_s, t.deadline_s) or r.delivered_g != c.delivered_g:
		return false
	if r.held_mcr != c.escrow_mcr or r.paid_mcr != c.delivered_g * c.price_mcr_g:
		return false
	if r.refunded_mcr != c.grams * c.price_mcr_g - r.paid_mcr - r.held_mcr:
		return false
	if c.tag != "" and c.tag != r.tag:
		return false
	match c.status:
		"open": return r.status == "reserved" if c.tag == "" else r.status in ["loaded", "outbound", "holding"]
		"delivered": return r.status in ["turnaround", "returning", "delivered"]
		"cancelled": return r.status in ["cancelled", "missed", "lost"]
		_: return c.status == r.status


static func _trips(s: Dictionary, world, totals: Dictionary) -> bool:
	var issued := {}
	var controlled := {}
	var pending := []
	for i in s.runs.size():
		var id := "trip-%d" % (i + 1)
		var r = s.runs.get(id)
		if not r is Dictionary or not r.get("line") is String or not s.routes.has(r.line):
			return false
		var line: Dictionary = s.routes[r.line]
		if not _shape(r, Terms.trip(id, line)) or r.id != id or not Terms.problem(world, r.terms).is_empty():
			return false
		if r.due_s < 0 or r.due_s - r.terms.lead_s > s.clock_s or Terms.plus(r.due_s, r.terms.deadline_s) < 0:
			return false
		if r.status in Terms.OPEN:
			pending.append(id)
		elif r.status not in Terms.CLOSED:
			return false
		if not _match(r, world.exchange):
			return false
		if r.contract != "":
			if issued.has(r.contract):
				return false
			issued[r.contract] = true
		if not world.exchange.state.pods.has(r.tag):
			return false
		if r.controlling:
			var goal: String = r.terms.origin if r.status == "returning" else r.terms.destination
			if r.status not in ["outbound", "holding", "turnaround", "returning"] or r.goal != goal:
				return false
			if not r.terms.delegate or controlled.has(r.tag) or r.terms.tag != r.tag:
				return false
			if not Ports.guiding(Ports.describe(world, r.tag), goal):
				return false
			controlled[r.tag] = true
		elif r.goal != "" or r.poll_s != -1 or r.status in ["turnaround", "returning"]:
			return false
		for field in ["departed_s", "arrival_s", "home_s"]:
			if r[field] < -1 or r[field] > s.clock_s:
				return false
		var sums: Dictionary = totals[r.line]
		for key in Terms.AMOUNTS:
			if r[key] < 0 or Terms.plus(sums[key], r[key]) < 0:
				return false
			sums[key] += r[key]
		if r.status in ["delivered", "turnaround", "returning"]:
			sums.delivered += 1
		if r.status in ["missed", "expired"]:
			sums[r.status] += 1
	return pending == s.active


static func _receipt(e: Dictionary, s: Dictionary, x) -> bool:
	if e.receipt.is_empty():
		return e.kind not in ["reserved", "release", "payment"]
	if e.run == "" or not x.state.receipts.has(e.receipt):
		return false
	var record: Dictionary = x.state.receipts[e.receipt]
	var contract: String = s.runs[e.run].contract
	if record.time_s != e.time_s or contract.is_empty():
		return false
	match e.kind:
		"reserved": return record.kind == "reserve" and e.receipt == contract
		"loaded":
			if record.kind == "accept":
				return e.receipt == contract
			if record.kind != "load":
				return false
		"payment":
			if record.kind != "deliver":
				return false
		"release":
			if record.kind != "cancel":
				return false
		_: return false
	var request: Array = x.request(e.receipt)
	return not request.is_empty() and request[1][0] == contract


static func _events(s: Dictionary, totals: Dictionary, x) -> bool:
	var previous := 0
	var seen := {}
	var model := {"seq": 0, "time_s": 0, "line": "", "run": "", "kind": "", "detail": "", "receipt": ""}
	for i in s.events.size():
		var e = s.events[i]
		if not _shape(e, model) or e.seq != i + 1 or e.time_s < previous or e.time_s > s.clock_s:
			return false
		if not totals.has(e.line):
			return false
		if e.run != "" and (not s.runs.has(e.run) or s.runs[e.run].line != e.line):
			return false
		if not _receipt(e, s, x):
			return false
		if e.kind == "skipped":
			if not e.detail.is_valid_int() or e.detail.to_int() <= 0:
				return false
			totals[e.line].missed += e.detail.to_int()
		elif e.kind == "scheduled":
			if e.run == "" or seen.has(e.run):
				return false
			seen[e.run] = "waiting"
		elif e.kind in Terms.OPEN or e.kind in Terms.CLOSED:
			if not seen.has(e.run):
				return false
			seen[e.run] = e.kind
		elif e.kind not in ["create", "edit", "attention", "pause", "resume", "manual", "close",
				"delegate", "arrived", "home", "payment", "release", "settled", "reassigned"]:
			return false
		previous = e.time_s
	for id in s.runs:
		if seen.get(id) != s.runs[id].status:
			return false
	for line in s.routes:
		for key in Terms.AMOUNTS + ["delivered", "expired", "missed"]:
			if s.routes[line][key] != totals[line][key]:
				return false
	return true


static func read(data: Variant, world) -> Dictionary:
	if not data is Dictionary or data.size() != 2 or not data.get("schema") is String or data.schema != Terms.VERSION:
		return {}
	var s = Exchange._wire(data.get("state"), false)
	if not _shape(s, Terms.initial()) or s.clock_s != world.exchange.state.clock_s or s.clock_s != floori(world.clock_s):
		return {}
	var totals := {}
	for i in s.routes.size():
		var id := "line-%d" % (i + 1)
		var line = s.routes.get(id)
		var empty := Terms.line(id, Terms.form(world))
		if not _shape(line, empty) or line.id != id or not Terms.problem(world, line.terms).is_empty():
			return {}
		if line.next_s < -1 or line.last_s < -1 or (line.next_s >= 0 and line.enabled and (
				line.next_s - line.terms.lead_s <= s.clock_s or Terms.plus(line.next_s, line.terms.deadline_s) < 0)):
			return {}
		totals[id] = empty
	if not _trips(s, world, totals) or not _events(s, totals, world.exchange):
		return {}
	return s

extends "res://client/service/desk.gd"
## Orders are requests. Only the host may change the timetable and world.
signal command(action: String, args: Dictionary)
signal advance(seconds: float)
signal desk()

const Schedule = preload("res://core/service/schedule.gd")
const Ports = preload("res://core/service/ports.gd")
const Terms = preload("res://core/service/terms.gd")
const Units = preload("res://client/trade/units.gd")
const CAUSES := {
	"stock": "Short supply", "funds": "Buyer needs funds", "budget": "Budget committed",
	"location": "Confirm physical contact", "origin": "Away from origin", "capacity": "Storage full",
	"manual": "Ready for pilot", "engine": "Engine or fuel unavailable", "in_use": "Carrier on another trip",
	"deck": "Select another deck", "support": "Secure the aircraft", "diverted": "At another port",
}
const REMEDIES := {
	"stock": "Make or buy stock at the origin. Check again before the window closes.",
	"funds": "The buyer cannot cover the escrow. Try a smaller future order or a different customer.",
	"budget": "This line has committed its budget. Raise the budget or release an open hold.",
	"location": "Confirm the current berth in Flight. The manifest and the carrier disagree.",
	"origin": "Bring this carrier to the origin before departure closes.",
	"capacity": "Make room in the receiving store. Unaccepted freight remains aboard.",
	"manual": "Fly the loaded carrier to the customer. Payment follows physical contact.",
	"engine": "Check fuel and restart the engine before asking for a guided departure.",
	"in_use": "Another dispatch is guiding this aircraft. Take over from that line to change course.",
	"support": "Secure the aircraft at the departure deck for an automatic crossing.",
	"diverted": "The vehicle arrived elsewhere. Recover it or fly to the agreed customer.",
}
const ACTIVITY := {
	"create": "Timetable created", "edit": "Future terms updated", "pause": "Future trips paused",
	"resume": "Service resumed", "manual": "Pilot in control", "delegate": "Guidance delegated",
	"scheduled": "Reservation opened", "reserved": "Stock held", "loaded": "Aboard carrier",
	"outbound": "Under way", "holding": "Awaiting storage", "turnaround": "Preparing return",
	"returning": "Flying home", "home": "Secured at origin", "delivered": "Order complete",
	"missed": "Departure missed", "cancelled": "Trip cancelled", "expired": "Agreement expired",
	"lost": "Carrier lost", "close": "Service stopped", "settled": "External settlement",
}
var draft := {}
var line_id := ""
var trip_id := ""
var history_page := 0
var _page := 0
var _world
var _services: Schedule
var _notice := ""
var _dirty := false
var _hydrating := false
var _trips := []
var _history := []
var _event_count := -1


func _ready() -> void:
	layout(_act, _edited, _reverse)
	UI.paint(_buttons.Apply, UI.SEA, UI.DARK)
	if _services:
		_form()
		_refresh()


func present(world, services: Schedule) -> void:
	var fresh: bool = _services != services or _world != world
	_world = world
	_services = services
	if fresh or (not line_id.is_empty() and not services.state.routes.has(line_id)):
		var initial := ""
		if not services.state.active.is_empty():
			initial = services.state.runs[services.state.active[-1]].line
		elif not services.state.routes.is_empty():
			initial = "line-%d" % services.state.routes.size()
		_select(initial)
	elif draft.get("tag", "").is_empty() and not _carriers().is_empty():
		_select(line_id)
	_refresh()


func set_notice(message: String) -> void:
	_notice = message
	_refresh()


func _carriers() -> Array:
	var result := []
	for i in _world.ships.size():
		result.append(_world.pod_tag(i))
	var aircraft = _world.get("aircraft")
	if aircraft is Array:
		for i in aircraft.size():
			result.append("air-%d" % (i + 1))
	return result


func _select(id: String) -> void:
	line_id = id
	trip_id = ""
	history_page = 0
	_event_count = -1
	_notice = ""
	_dirty = false
	if id.is_empty():
		var tags := _carriers()
		var tag: String = "" if tags.is_empty() else tags[0]
		if _world.selected >= 0:
			tag = _world.pod_tag(_world.selected)
		draft = Terms.form(_world, tag)
	else:
		draft = _services.state.routes[id].terms.duplicate()
		_page = floori((id.trim_prefix("line-").to_int() - 1) / float(ROWS))
	_form()


func _form() -> void:
	if _fields.is_empty():
		return
	_hydrating = true
	for id in INPUTS:
		var value = draft[INPUTS[id]]
		var copy := str(value)
		if id in ["Budget", "Amount"]:
			copy = "" if value < 0 else Units.decimal(value)
		_fields[id].text = copy
	_hydrating = false


func _edited(value: String, id: String) -> void:
	if _hydrating or not _services or id == "JumpSpan":
		return
	match id:
		"Name": draft.name = value.strip_edges()
		"Amount": draft.grams = Units.grams(value)
		"Budget": draft.budget_mcr = -1 if value.strip_edges().is_empty() else Units.grams(value)
		_: draft[INPUTS[id]] = Units.integer(value)
	_dirty = true
	_notice = ""
	_refresh()


func _reverse(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_pick(id, -1)
		accept_event()


func _pick(id: String, direction: int) -> void:
	var values: Array
	match id:
		"Vehicle": values = _carriers()
		"Origin", "Destination":
			values = _world.exchange.state.ports.keys()
			values.sort()
		"Cargo":
			var options := {}
			for item in _world.exchange.state.lots.values():
				options[item.cargo_id] = true
			for key in _world.exchange.recipes():
				options[key] = true
			values = options.keys()
			values.sort()
	if values.is_empty():
		return
	var key: String = PICKERS[id]
	var index := posmod(values.find(draft[key]) + direction, values.size())
	draft[key] = values[index]
	if id == "Vehicle" and line_id.is_empty() and not _dirty:
		draft = Terms.form(_world, draft.tag)
		_form()
	else:
		_dirty = true
		if id == "Vehicle" and Ports.deck(Ports.describe(_world, draft.tag), draft.origin) < 0:
			draft.delegate = false
	_notice = ""
	_refresh()


func _save() -> void:
	var failure := Terms.problem(_world, draft)
	if draft.tag.is_empty():
		failure = "Commission a carrier in the shipyard or an aircraft at the airfield."
	if draft.budget_mcr == -1 and not _fields.Budget.text.strip_edges().is_empty():
		failure = "Enter the spending envelope in credits, or leave it blank for no limit."
	if not failure.is_empty():
		set_notice(failure)
		return
	var args := draft.duplicate()
	var routes: Dictionary = _services.state.routes
	if line_id.is_empty():
		var before := routes.size()
		command.emit("create", args)
		if routes.size() > before:
			_select("line-%d" % routes.size())
	else:
		args.id = line_id
		command.emit("edit", args)
		if routes[line_id].terms == draft:
			_select(line_id)


func _act(id: String) -> void:
	if not _services:
		return
	_notice = ""
	if PICKERS.has(id):
		_pick(id, 1)
		return
	if id.begins_with("Line"):
		var number := _page * ROWS + id.trim_prefix("Line").to_int() + 1
		_select("line-%d" % number)
	else:
		match id:
			"Desk": desk.emit()
			"New": _select("")
			"Reset": _select(line_id)
			"Apply": _save()
			"Soon":
				_fields.First.text = str(ceili(_world.clock_s) + 60)
				_edited(_fields.First.text, "First")
			"Partial":
				_dirty = true
				draft.partial = not draft.partial
			"Guidance":
				_dirty = true
				draft.delegate = not draft.delegate
			"PrevPage": _page -= 1
			"NextPage": _page += 1
			"Older": history_page += 1
			"Newer": history_page -= 1
			"PrevTrip", "NextTrip":
				if not _trips.is_empty():
					var at := _trips.find(trip_id) + (1 if id == "NextTrip" else -1)
					trip_id = _trips[posmod(at, _trips.size())]
			"NextEvent":
				var next := _services.next_epoch(_world)
				if is_finite(next):
					advance.emit(next - _world.clock_s)
			"Jump":
				var span := Units.integer(_fields.JumpSpan.text)
				if span > 0:
					advance.emit(float(span))
				else:
					_notice = "Enter a positive number of seconds to advance."
			"Pause":
				var enabled: bool = _services.state.routes[line_id].enabled
				command.emit("pause" if enabled else "resume", {"id": line_id})
			"Cancel": command.emit("cancel", {"run": trip_id})
			"Close":
				command.emit("close", {"id": line_id})
				draft.delegate = _services.state.routes[line_id].terms.delegate
			"Retry": command.emit("retry", {})
			"Takeover":
				command.emit("manual" if _delegated() else "delegate", {"id": line_id})
				draft.delegate = _services.state.routes[line_id].terms.delegate
	if is_inside_tree():
		_refresh()


func _delegated() -> bool:
	if line_id.is_empty():
		return false
	if _services.state.routes[line_id].terms.delegate:
		return true
	for id in _services.state.active:
		var r: Dictionary = _services.state.runs[id]
		if r.line == line_id and r.terms.delegate:
			return true
	return false


func _index() -> void:
	if _event_count == _services.state.events.size():
		return
	_event_count = _services.state.events.size()
	var follow: bool = _trips.is_empty() or trip_id == _trips[-1] or trip_id.is_empty()
	_trips.clear()
	_history.clear()
	for e in _services.state.events:
		if e.line == line_id:
			_history.append(e)
			if e.kind == "scheduled":
				_trips.append(e.run)
	if follow and not _trips.is_empty():
		trip_id = _trips[-1]


func _lines() -> void:
	var routes: Dictionary = _services.state.routes
	var pages := maxi(1, ceili(routes.size() / float(ROWS)))
	_page = clampi(_page, 0, pages - 1)
	_labels.Lines.text = "Lines   ·   %d" % routes.size()
	_labels.Page.text = "%d / %d" % [_page + 1, pages]
	_labels.Empty.text = "" if not routes.is_empty() else "No services yet. Choose a carrier and customer, then schedule the first departure."
	_buttons.NextPage.disabled = _page + 1 >= pages
	_buttons.PrevPage.disabled = _page == 0
	for i in ROWS:
		var id := "line-%d" % (_page * ROWS + i + 1)
		var b: Button = _buttons["Line%d" % i]
		b.visible = routes.has(id)
		for prefix in ["LineName", "LineRoute", "LineStatus"]:
			_labels[prefix + str(i)].visible = b.visible
		if not b.visible:
			continue
		var line: Dictionary = routes[id]
		var t: Dictionary = line.terms
		UI.paint(b, CURRENT if id == line_id else SOFT)
		_labels["LineName%d" % i].text = t.name
		_labels["LineRoute%d" % i].text = "%s   →   %s" % [t.origin.capitalize(), t.destination.capitalize()]
		var status: String = "Every %s" % UI.clock(t.period_s) if line.enabled else "Paused"
		var alert: bool = not line.enabled
		for trip in _services.state.active:
			var r: Dictionary = _services.state.runs[trip]
			if r.line == id:
				status = _status(r)
				alert = r.issue != ""
				break
		var row: Label = _labels["LineStatus%d" % i]
		row.text = status
		row.add_theme_color_override("font_color", UI.SUN if alert else UI.SEA)
	var held := 0
	var earned := 0
	for line in routes.values():
		held += line.held_mcr
		earned += line.paid_mcr
	_labels.Carrier.text = Units.cash(_world.exchange.state.balance_mcr.carrier)
	_labels.Held.text = Units.cash(held)
	_labels.Earned.text = Units.cash(earned)


func _hint(run: Dictionary) -> String:
	if not _notice.is_empty():
		return _notice
	if draft.tag.is_empty():
		return "Commission a carrier in the shipyard or an aircraft at the airfield."
	if draft.delegate and Ports.deck(Ports.describe(_world, draft.tag), draft.destination) < 0:
		return "Only aircraft can guide a deck-to-deck service. Choose manual flight for other routes."
	if _dirty:
		return "Open trips keep their agreed terms." if line_id else "Review amount, customer and control before scheduling."
	if REMEDIES.has(run.get("issue", "")):
		return REMEDIES[run.issue]
	if run.get("status", "") in ["missed", "expired", "cancelled"]:
		return "Unpaid funds released. Loaded goods remain with the carrier."
	if _delegated() or draft.delegate:
		return "Guidance flies both legs. Choose Take over for immediate manual flight."
	return "Times use campaign seconds. Your pilot flies the route. Delivery requires real contact."


func _terms(run: Dictionary) -> void:
	_labels.Heading.text = "New service" if line_id.is_empty() else "Future departures"
	_labels.Draft.text = "Unsaved changes" if _dirty else ""
	_buttons.Apply.text = "Schedule service" if line_id.is_empty() else "Apply changes"
	var place := Ports.describe(_world, draft.tag)
	_buttons.Vehicle.text = place.get("name", "Select carrier") + "    ›"
	for key in ["Origin", "Destination", "Cargo"]:
		_buttons[key].text = draft[PICKERS[key]].capitalize() + "    ›"
	_buttons.Partial.text = "Allowed" if draft.partial else "Exact only"
	_buttons.Guidance.text = "Guide both legs" if draft.delegate else "Manual"
	UI.paint(_buttons.Guidance, UI.SUN if draft.delegate else UI.EDGE, UI.DARK if draft.delegate else UI.TEXT)
	UI.paint(_buttons.Partial, CURRENT if draft.partial else UI.EDGE)
	var quote := Units.quote(draft.grams, draft.price_mcr_g)
	var market = _world.exchange
	var cash: int = market.state.balance_mcr.get(draft.destination, 0)
	_labels.Quote.text = "Full order   %s      ·      Buyer cash   %s" % [quote, Units.cash(cash)]
	var free: int = market.available_g(draft.origin, draft.cargo_id, "carrier")
	var aboard: int = market.cargo_g(draft.tag)
	_labels.Stock.text = "Available at %s   %s      ·      Aboard   %s" % [
		draft.origin.capitalize(), Units.kg(free), Units.kg(aboard)]
	_labels.Notice.text = _hint(run)
	var warn: bool = not _notice.is_empty() or not run.get("issue", "").is_empty() or draft.tag.is_empty()
	_labels.Notice.add_theme_color_override("font_color", UI.SUN if warn else UI.SUB)


func _status(run: Dictionary) -> String:
	if run.issue != "":
		return CAUSES.get(run.issue, run.issue.capitalize())
	return ACTIVITY.get(run.status, run.status.capitalize())


func _details(run: Dictionary) -> void:
	var line: Dictionary = _services.state.routes.get(line_id, {})
	var t: Dictionary = run.get("terms", line.get("terms", draft))
	var tag: String = run.get("tag", t.tag)
	var place := Ports.describe(_world, tag)
	var aircraft: bool = place.get("kind") == "aircraft"
	var port: String = place.get("port", "")
	var back: bool = run.get("status", "") in ["turnaround", "returning"] or run.get("home_s", -1) >= 0
	_diagram.present(port, t.origin, t.destination, aircraft, back, run.get("issue", "") != "", not place.is_empty())
	_labels.Trip.text = "Dispatch %s" % trip_id.trim_prefix("trip-") if trip_id else "Dispatch preview"
	_labels.LeftPort.text = t.origin.capitalize()
	_labels.RightPort.text = t.destination.capitalize()
	_labels.VehicleName.text = place.get("name", "No carrier")
	_labels.State.text = _status(run) if run else "Awaiting dispatch"
	if run.get("controlling", false):
		_labels.State.text += "   ·   Guided"
	_labels.State.add_theme_color_override("font_color", UI.SUN if run.get("issue", "") != "" else UI.SEA)
	_labels.Receipt.text = "Paid   %s    ·    Held   %s" % [
		Units.cash(run.get("paid_mcr", 0)), Units.cash(run.get("held_mcr", 0))]
	_labels.Actual.text = "Received   %s   of   %s" % [
		Units.kg(run.get("delivered_g", 0)), Units.kg(run.get("grams", t.grams) if run.get("grams", 0) > 0 else maxi(0, t.grams))]
	if aircraft and run.get("fuel_used_kg", 0.0) > 0.0:
		_labels.Actual.text += "   ·   %.1f kg fuel used" % run.fuel_used_kg
	var next: int = line.get("next_s", draft.first_s)
	_labels.Next.text = "Next departure   %s" % UI.clock(next) if next >= 0 else "No future departure"
	if line and not line.enabled:
		_labels.Next.text = "Future orders paused"
	if run and run.status in Terms.OPEN:
		var epoch: int = run.due_s
		var caption := "Departure"
		if run.status in ["returning", "turnaround"]:
			epoch = run.return_s
			caption = "Return"
		elif run.status in ["outbound", "holding"]:
			epoch += t.deadline_s
			caption = "Delivery due"
		elif _world.clock_s >= epoch:
			epoch += t.window_s
			caption = "Window closes"
		_labels.Next.text = "%s   %s" % [caption, UI.clock(epoch)]
	for id in ["PrevTrip", "NextTrip"]:
		_buttons[id].disabled = _trips.size() < 2
	for id in ["Close", "Pause", "Retry"]:
		_buttons[id].disabled = line.is_empty()
	_buttons.Pause.text = "Pause" if line.get("enabled", true) else "Resume"
	_buttons.Cancel.disabled = run.is_empty() or run.status in Terms.CLOSED
	var control := _delegated()
	_buttons.Takeover.text = "Take over" if control else ("Delegate" if aircraft else "Pilot flight")
	_buttons.Takeover.disabled = line.is_empty() or not (control or aircraft)
	UI.paint(_buttons.Takeover, UI.SUN if control else UI.EDGE, UI.DARK if control else UI.TEXT)
	_buttons.Takeover.tooltip_text = "Restore manual control now" if control else "Allow guidance for pending and future aircraft dispatches"


func _describe(e: Dictionary) -> String:
	if e.kind == "attention":
		return CAUSES.get(e.detail, e.detail.capitalize())
	if e.kind == "arrived":
		return "Reached " + e.detail.capitalize()
	if e.kind == "skipped":
		return e.detail + " missed windows"
	var text: String = ACTIVITY.get(e.kind, e.kind.capitalize())
	if e.receipt != "":
		var receipt: Dictionary = _world.exchange.state.receipts.get(e.receipt, {})
		if receipt.has("refund_mcr"):
			return "Refunded   " + Units.cash(receipt.refund_mcr)
		if receipt.has("paid_mcr"):
			return "Paid   " + Units.cash(receipt.paid_mcr)
		if receipt.has("grams"):
			text += "   ·   " + Units.kg(receipt.grams)
	return text


func _log() -> void:
	var pages := maxi(1, ceili(_history.size() / float(RECEIPTS)))
	history_page = clampi(history_page, 0, pages - 1)
	_buttons.Older.disabled = history_page >= pages - 1
	_buttons.Newer.disabled = history_page == 0
	_labels.LogPage.text = "%d / %d" % [history_page + 1, pages]
	for i in RECEIPTS:
		var n := _history.size() - 1 - history_page * RECEIPTS - i
		var stamp: Label = _labels["Date%d" % i]
		var row: Label = _labels["Log%d" % i]
		if n >= 0:
			var e: Dictionary = _history[n]
			stamp.text = UI.clock(e.time_s)
			row.text = _describe(e)
			var caution: bool = e.kind in ["attention", "missed", "expired", "lost"]
			row.add_theme_color_override("font_color", UI.SUN if caution else UI.TEXT)
		else:
			row.text = "No dispatches yet" if i == 0 else ""
			stamp.text = ""


func _refresh() -> void:
	if not _services or _fields.is_empty():
		return
	_index()
	_labels.Clock.text = "T +   " + UI.clock(_world.clock_s)
	_buttons.NextEvent.disabled = not is_finite(_services.next_epoch(_world))
	var run: Dictionary = _services.state.runs.get(trip_id, {})
	_lines()
	_terms(run)
	_details(run)
	_log()

extends Control
## Fleet service desk. The host owns the clock, save and flight controls.

signal navigate(page: String)
signal message(text: String)
signal jump(seconds: float)

const UI = preload("res://client/program/palette.gd")
const Charts = preload("res://client/campaign/charts.gd")
const Terms = preload("res://core/campaign/terms.gd")
const TABS := ["Services", "Procurement", "Accounts", "Timeline"]
const ROWS := 7

var _world
var _source := {}
var _view := {}
var _parts := {}
var _tab := "Services"
var _offer := "orbit"
var _job_id := ""
var _order_id := ""
var _entry := 0
var _notice := ""
var _error := false


func _ready() -> void:
	size = Vector2(1280, 800)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for item in [["GoHome", "Program", "Home"], ["GoYard", "Shipyard", "Yard"],
			["GoFlight", "Flight", "Flight"], ["GoRoutes", "Routes", "Routes"]]:
		var x := 766 + 125 * _parts.size()
		_button(item[0], item[1] + "  →", Rect2(x, 97, 115, 42), navigate.emit.bind(item[2]))
	_field("Opening", Rect2(55, 418, 274, 47), Terms.credits(Terms.START_MCR))
	_button("Start", "Open service account", Rect2(55, 622, 540, 52), _cash_action.bind("start"), true)
	for i in TABS.size():
		var tab: String = TABS[i]
		_button(tab, tab, Rect2(366 + 225 * i, 156, 215, 45), _choose.bind(tab))
	_button("Enrollment", "", Rect2(44, 639, 289, 49), _enrollment)
	_arrows("Offer", 723, 768, 231, _cycle_offer)
	_field("Deadline", Rect2(387, 532, 196, 42), "900")
	_parts.Deadline.placeholder_text = "No deadline"
	_parts.Deadline.tooltip_text = "Seconds from now. Clear the field to remove the deadline."
	_parts.Deadline.text_changed.connect(func(_text): queue_redraw())
	_button("NoDeadline", "No deadline", Rect2(595, 532, 211, 42), _clear_deadline)
	_button("Book", "Accept service", Rect2(387, 643, 419, 46), _book, true)
	_button("Adopt", "Enroll at cost", Rect2(387, 643, 419, 46), _adopt, true)
	_button("FirstBuild", "Order a ship  →", Rect2(387, 643, 419, 46), _choose.bind("Procurement"), true)
	_arrows("Job", 1152, 1197, 231, _cycle_job)
	_button("JumpDeadline", "To deadline", Rect2(861, 643, 184, 46), _jump_due)
	_button("Cancel", "Cancel service", Rect2(1055, 643, 180, 46), _cancel)
	_button("ViewReceipt", "Open receipt  →", Rect2(861, 643, 374, 46), _receipt)
	_button("Order", "Order from yard", Rect2(387, 643, 419, 46), _order, true)
	_arrows("Build", 1152, 1197, 231, _cycle_order)
	_button("JumpReady", "To completion", Rect2(861, 643, 184, 46), _jump_ready)
	_button("Collect", "Collect ship", Rect2(861, 643, 184, 46), _collect, true)
	_button("CancelOrder", "Cancel order", Rect2(1055, 643, 180, 46), _cancel_order)
	_button("ToServices", "View services  →", Rect2(861, 643, 374, 46), _choose.bind("Services"))
	_field("Advance", Rect2(387, 548, 419, 43), "1000")
	_button("Loan", "Draw credit", Rect2(387, 643, 204, 46), _cash_action.bind("loan"), true)
	_button("Repay", "Repay principal", Rect2(601, 643, 205, 46), _cash_action.bind("repay"))
	_button("Inspect", "Inspect capsule", Rect2(861, 643, 374, 46), _inspect, true)
	_arrows("Entry", 749, 794, 231, _cycle_entry)
	for i in ROWS:
		var b := _button("Row%d" % i, "", Rect2(387, 282 + i * 58, 445, 52), _select_entry.bind(i))
		UI.text(b, Rect2(12, 3, 303, 24), "", 15).name = "Title"
		UI.text(b, Rect2(12, 26, 416, 21), "", 14, UI.SUB).name = "Stamp"
		UI.text(b, Rect2(307, 3, 125, 24), "", 14, UI.SEA, true).name = "Amount"


func _button(id: String, copy: String, rect: Rect2, action: Callable, accent := false) -> Button:
	var b := UI.button(self, id, rect, copy, action, accent, 15)
	_parts[id] = b
	return b


func _arrows(id: String, x: int, x2: int, y: int, action: Callable) -> void:
	_button("Prev" + id, "‹", Rect2(x, y, 38, 38), action.bind(-1)).tooltip_text = "Previous " + id.to_lower()
	_button("Next" + id, "›", Rect2(x2, y, 38, 38), action.bind(1)).tooltip_text = "Next " + id.to_lower()


func _field(id: String, rect: Rect2, initial: String) -> void:
	var field := LineEdit.new()
	field.name = id
	field.position = rect.position
	field.size = rect.size
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.text = initial
	field.add_theme_font_size_override("font_size", 18)
	field.add_theme_color_override("font_color", UI.TEXT)
	field.add_theme_stylebox_override("normal", UI.box(UI.DARK, 7, UI.EDGE))
	field.add_theme_stylebox_override("focus", UI.box(Color.TRANSPARENT, 7, UI.SEA))
	add_child(field)
	_parts[id] = field


func present(world) -> void:
	if _view and _view.clock_s != world.clock_s:
		_notice = ""
	if not is_same(_source, world.campaign.state):
		_source = world.campaign.state
		_order_id = ""
		_job_id = ""
		_entry = 0
		_notice = ""
		_tab = "Services"
	_world = world
	_refresh()


func _show(ids: Array) -> void:
	for id in ids:
		_parts[id].visible = true


func _show_arrows(id: String, total: int) -> void:
	for prefix in ["Prev", "Next"]:
		var b: Button = _parts[prefix + id]
		b.visible = true
		b.disabled = total < 2


static func _tint(b: Button, active: bool) -> void:
	if b.get_meta("active", not active) != active:
		b.set_meta("active", active)
		UI.paint(b, Color("194844") if active else Color("152f44"), UI.SEA if active else UI.TEXT)


func _refresh() -> void:
	_view = _world.campaign.inspect(_world)
	for c in _parts.values():
		c.visible = false
	_show(["GoHome", "GoYard", "GoFlight", "GoRoutes"])
	_parts.GoFlight.disabled = _view.selected < 0
	queue_redraw()
	if not _view.started:
		_show(["Opening", "Start"])
		return
	_show(TABS)
	for tab in TABS:
		_tint(_parts[tab], tab == _tab)
	_parts.Enrollment.visible = true
	_parts.Enrollment.text = "●   Auto enrollment on" if _view.enrolled else "○   Auto enrollment off"
	_tint(_parts.Enrollment, _view.enrolled)
	_parts.Enrollment.tooltip_text = "Include future rocket builds in the operating account. Current commitments continue."
	if not _view.orders.has(_order_id) and _view.orders:
		_order_id = _view.orders.keys().back()
	if not _view.jobs.has(_job_id) and _view.jobs:
		_job_id = _view.jobs.keys().back()
	match _tab:
		"Services":
			_services()
		"Procurement":
			_procurement()
		"Accounts":
			_show(["Advance", "Loan", "Repay", "Inspect"])
			_parts.Repay.disabled = _view.debt_mcr == 0
			_parts.Inspect.disabled = _view.inspection.is_empty()
		"Timeline":
			_history()


func _services() -> void:
	_show_arrows("Offer", Terms.TOPICS.size())
	_show_arrows("Job", _view.jobs.size())
	_show(["Deadline", "NoDeadline"])
	if _view.selected < 0:
		_parts.FirstBuild.visible = true
	elif not _view.asset:
		_parts.Adopt.visible = true
		_parts.Adopt.text = "Enroll for %s cr" % Terms.credits(_view.enroll_mcr)
	else:
		_parts.Book.visible = true
		_parts.Book.text = "Accept for " + _view.asset.tag.capitalize()
	if _job_id:
		var j: Dictionary = _view.jobs[_job_id]
		if j.status == "open":
			_show(["JumpDeadline", "Cancel"])
			_parts.JumpDeadline.disabled = j.deadline_s < 0.0
			_parts.JumpDeadline.text = "To deadline" if j.deadline_s > _view.clock_s else "+ 1 s"
		else:
			_parts.ViewReceipt.visible = true


func _procurement() -> void:
	_parts.Order.visible = true
	_parts.Order.disabled = _view.draft.is_empty()
	if _view.draft:
		_parts.Order.text = "Reserve for %s cr" % Terms.credits(_view.draft.standard_mcr)
	_show_arrows("Build", _view.orders.size())
	if _order_id:
		var status: String = _view.orders[_order_id].status
		_parts.JumpReady.visible = status == "building"
		_parts.Collect.visible = status == "ready"
		_parts.CancelOrder.visible = status in ["ready", "building"]
		_parts.ToServices.visible = status in ["collected", "cancelled"]


func _history() -> void:
	var entries: Array = _view.journal
	_show_arrows("Entry", entries.size())
	if _entry <= 0 or _entry > entries.size():
		_entry = entries.size()
	var offset: int = entries.size() - _entry
	var first := entries.size() - (offset - posmod(offset, ROWS))
	for i in ROWS:
		if i >= first:
			continue
		var b: Button = _parts["Row%d" % i]
		var line: Dictionary = entries[first - i - 1]
		b.visible = true
		b.set_meta("serial", line.serial)
		_tint(b, line.serial == _entry)
		var change := ("+" if line.change_mcr > 0 else "") + Terms.credits(line.change_mcr)
		b.get_node("Title").text = line.title
		b.get_node("Stamp").text = "T+ %s    •    %s" % [UI.clock(line.epoch_s), line.id]
		b.get_node("Amount").text = change if line.change_mcr else "—"
		b.get_node("Amount").add_theme_color_override("font_color", UI.SUN if line.change_mcr < 0 else UI.SEA)
		b.accessibility_name = line.title + ", " + change + " credits"
		b.tooltip_text = line.title + "   /   " + line.id


func _choose(tab: String) -> void:
	_tab = tab
	_notice = ""
	if tab == "Timeline":
		_entry = _view.journal.size()
	_refresh()


func _say(copy: String, error := false) -> void:
	_notice = copy
	_error = error
	message.emit(copy)
	queue_redraw()


func _send(kind: String, args: Array) -> void:
	var result: Dictionary = _world.fund(kind, args)
	if result.ok:
		if kind == "order":
			_order_id = result.id
		if kind == "book":
			_job_id = result.id
	_refresh()
	_say(result.reason, not result.ok)


func _cash_action(kind: String) -> void:
	var amount := Terms.parse_credits(_parts.Opening.text if kind == "start" else _parts.Advance.text)
	if amount < 0:
		_say("Enter a credit amount with up to three decimal places.", true)
		return
	_send(kind, [amount])


func _enrollment() -> void:
	_send("enrollment", [not _view.enrolled])


func _order() -> void:
	_send("order", [_world.draft])


func _collect() -> void:
	_send("collect", [_order_id])


func _cancel_order() -> void:
	_send("cancel_order", [_order_id])


func _adopt() -> void:
	_send("adopt", [_view.selected])


func _inspect() -> void:
	_send("inspect", [_view.selected])


func _deadline() -> float:
	var copy: String = _parts.Deadline.text.strip_edges()
	if not copy:
		return -1.0
	if not copy.is_valid_float() or copy.to_float() < 0:
		return NAN
	return _view.clock_s + copy.to_float()


func _book() -> void:
	var deadline := _deadline()
	if not is_finite(deadline):
		_say("Use nonnegative seconds or leave the deadline blank.", true)
		return
	_send("book", [_offer, _view.selected, deadline])


func _clear_deadline() -> void:
	_parts.Deadline.clear()
	queue_redraw()


func _cancel() -> void:
	_send("cancel", [_job_id])


func _jump(seconds: float) -> void:
	_notice = ""
	jump.emit(seconds)
	_refresh()


func _jump_due() -> void:
	var ahead: float = _view.jobs[_job_id].deadline_s - _view.clock_s
	_jump(ahead if ahead > 0.0 else 1.0)


func _jump_ready() -> void:
	_jump(_view.orders[_order_id].ready_s - _view.clock_s)


func _cycle_offer(step: int) -> void:
	var ids := Terms.TOPICS.keys()
	_offer = ids[posmod(ids.find(_offer) + step, ids.size())]
	_parts.Deadline.text = str(int(Terms.TOPICS[_offer].horizon_s))
	_refresh()


func _cycle_job(step: int) -> void:
	var ids: Array = _view.jobs.keys()
	_job_id = ids[posmod(ids.find(_job_id) + step, ids.size())]
	_refresh()


func _cycle_order(step: int) -> void:
	var ids: Array = _view.orders.keys()
	_order_id = ids[posmod(ids.find(_order_id) + step, ids.size())]
	_refresh()


func _cycle_entry(step: int) -> void:
	_entry = posmod(_entry - 1 + step, _view.journal.size()) + 1
	_refresh()


func _select_entry(index: int) -> void:
	_entry = _parts["Row%d" % index].get_meta("serial")
	_refresh()


func _receipt() -> void:
	for line in _view.journal:
		if line.id == _view.jobs[_job_id].settlement:
			_entry = line.serial
			_tab = "Timeline"
			_refresh()
			return


func _fit(copy: String, width: float, px: int) -> String:
	var font := get_theme_default_font()
	if font.get_string_size(copy, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= width:
		return copy
	var left := 0
	var right := copy.length()
	while right - left > 1:
		var middle := floori((left + right) * 0.5)
		var short := copy.left(middle) + "…"
		if font.get_string_size(short, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= width:
			left = middle
		else:
			right = middle
	return copy.left(left) + "…"


func _text(x: float, y: float, width: float, copy: String, px := 16,
		color := UI.TEXT, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(get_theme_default_font(), Vector2(x, y), _fit(copy, width, px),
		align, width, px, color)


func _paragraph(x: float, y: float, width: float, copy: String, lines: int, color: Color) -> void:
	var line := ""
	for word in copy.split(" "):
		var next := word if not line else line + " " + word
		if lines > 1 and _fit(next, width, 16) != next:
			_text(x, y, width, line, 16, color)
			line = word
			y += 22
			lines -= 1
		else:
			line = next
	_text(x, y, width, line, 16, color)


func _rule(x: int, y: int, width: int) -> void:
	draw_line(Vector2(x, y), Vector2(x + width, y), UI.EDGE)


func _panel(x: int, width: int, top := 216) -> void:
	draw_style_box(UI.box(UI.PANEL, 12, UI.EDGE), Rect2(x, top, width, 712 - top))


func _amount(x: int, y: int, w: int, name: String, amount: int, color := UI.TEXT) -> void:
	_text(x, y, w * 0.53, name, 15, UI.SUB)
	_text(x + w * 0.45, y, w * 0.55, Terms.credits(amount) + " cr", 16, color, HORIZONTAL_ALIGNMENT_RIGHT)


static func _color(status: String) -> Color:
	match status:
		"ready", "paid", "collected": return UI.SEA
		"failed", "expired": return UI.RED
		"cancelled": return UI.SUB
	return UI.SUN


static func _duration(seconds: float) -> String:
	if seconds >= float(Terms.MAX):
		return str(seconds) + " s"
	if seconds >= 86400.0:
		return "%d d  %s" % [floori(seconds / 86400.0), UI.clock(fposmod(seconds, 86400.0))]
	if seconds >= 60.0:
		return UI.clock(seconds)
	return "%.1f s" % seconds


func _draw() -> void:
	if _view.is_empty():
		return
	draw_rect(Rect2(0, 72, 1280, 728), UI.DARK)
	_text(24, 112, 710, "Service campaign", 29)
	var selected := "No vessel selected"
	if _view.selected >= 0:
		selected = Terms.tag(_view.selected).capitalize() + "   /   " + _world.plans[_view.selected].name
	_text(25, 138, 706, "%s   •   T+ %s" % [selected, UI.clock(_world.clock_s)], 16, UI.SUB)
	if not _view.started:
		_draw_opening()
	else:
		_balance()
		if _tab != "Timeline":
			_panel(366, 461)
			_panel(840, 416)
		match _tab:
			"Services": _draw_services()
			"Procurement": _draw_procurement()
			"Accounts": _draw_accounts()
			"Timeline": _draw_timeline()
	_footer()


func _draw_opening() -> void:
	_panel(24, 604, 156)
	_panel(642, 614, 156)
	Charts.compass(self, Vector2(526, 254))
	_text(55, 207, 387, "CAIRN  /  SHIPWRIGHTS", 15, UI.SEA)
	_text(55, 257, 387, "Fund a flight program", 30)
	_paragraph(55, 301, 385, "Choose your starting cash. Earn sponsorship by flying real missions and bringing ships home.", 3, UI.SUB)
	_text(55, 396, 500, "Opening balance in credits", 17)
	_text(348, 448, 247, "1 cr = 1,000 mcr", 16, UI.SUB)
	_rule(55, 491, 539)
	_paragraph(55, 526, 537, "Opening the account includes future rocket builds. Earlier ships remain independent until you choose to enroll them at cost.", 3, UI.TEXT)
	_text(55, 598, 537, "A shortfall leaves flight controls available.", 16, UI.SUN)
	_text(675, 207, 541, "First build estimate", 22)
	_text(675, 246, 541, _world.draft.name, 25, UI.SEA)
	if not _view.draft:
		_paragraph(675, 300, 540, "Add at least one stage in the shipyard to get a cost estimate.", 2, UI.SUB)
		return
	_breakdown(675, 276, 543, 38)
	_rule(675, 506, 543)
	_amount(675, 543, 543, "Reserved order", _view.draft.standard_mcr, UI.SEA)
	_amount(675, 579, 543, "Immediate build", _view.draft.instant_mcr, UI.SUN)
	_paragraph(675, 627, 541, "Reserve a matching design for %s to save %s cr in rush assembly costs." % [
		_duration(_view.draft.lead_s), Terms.credits(_view.draft.rush_mcr)], 3, UI.SUB)


func _breakdown(x: int, y: int, width: int, spacing: int) -> void:
	Charts.bill(self, _view.draft, Rect2(x, y, width, 9))
	for i in Charts.PARTS.size():
		var at := y + 42 + spacing * i
		draw_circle(Vector2(x + 5, at - 5), 4.5, Charts.COLORS[i], true, -1.0, true)
		_amount(x + 21, at, width - 21, Charts.LABELS[i], _view.draft[Charts.PARTS[i]])


func _balance() -> void:
	_panel(24, 329, 156)
	var color := UI.SEA if _view.cash_mcr >= 0 else UI.RED
	_text(44, 190, 288, "OPERATING CASH", 14, UI.SUB)
	_text(44, 231, 288, Terms.credits(_view.cash_mcr) + " cr", 28, color)
	_text(44, 260, 288, "Shortfall • see Accounts" if _view.cash_mcr < 0 else "Cash after reservations", 15, color)
	Charts.balance(self, Rect2(51, 289, 275, 73), _view.journal)
	_text(44, 392, 145, "Opening", 13, UI.SUB)
	_text(186, 392, 145, "Latest entry", 13, UI.SUB, HORIZONTAL_ALIGNMENT_RIGHT)
	_rule(44, 409, 288)
	_amount(44, 441, 288, "Earned", _view.earned_mcr, UI.SEA)
	_amount(44, 475, 288, "Spent", _view.spent_mcr)
	_amount(44, 509, 288, "Builds held", _view.committed_mcr, UI.SUN)
	_amount(44, 543, 288, "Sponsor escrow", _view.escrow_mcr, UI.SUN)
	_amount(44, 577, 288, "Debt", _view.debt_mcr)
	_rule(44, 594, 288)
	var fleet := "1 funded vessel" if _view.assets.size() == 1 else "%d funded vessels" % _view.assets.size()
	_text(44, 621, 288, fleet, 15, UI.SUB)


func _draw_services() -> void:
	var offer: Dictionary = Terms.TOPICS[_offer]
	_text(387, 257, 315, "Service offers", 21)
	_text(387, 303, 418, offer.issuer, 16, UI.SEA)
	_text(387, 339, 418, offer.title, 24)
	_text(387, 378, 418, Terms.credits(offer.award_mcr) + " cr", 26, UI.SUN)
	_paragraph(387, 412, 418, offer.proof, 3, UI.SUB)
	_rule(387, 474, 419)
	_text(387, 511, 419, "Time allowed in seconds", 16)
	var until := _deadline()
	var copy := "No deadline"
	if not is_finite(until):
		copy = "Enter a valid duration."
	elif until >= 0 and until < float(Terms.MAX):
		copy = "Due at T+ " + UI.clock(until)
	elif until >= 0:
		copy = "Due at T+ " + str(until) + " s"
	if _view.selected >= 0 and not _view.asset:
		copy = "Enroll this independent vessel to book."
	_text(387, 611, 418, copy, 16, UI.SUB)
	_text(861, 257, 275, "Mission ledger", 21)
	if not _job_id:
		Charts.compass(self, Vector2(1048, 376))
		_text(861, 501, 374, "No services yet", 22, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
		_paragraph(878, 548, 343, "Choose a funded vessel and a service. Payment follows the flight evidence automatically.", 4, UI.SUB)
		return
	var job: Dictionary = _view.jobs[_job_id]
	var color := _color(job.status)
	_text(861, 302, 209, job.id + "   /   " + job.ship.capitalize(), 15, UI.SUB)
	_text(1069, 302, 166, "●   " + job.status.capitalize(), 15, color, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(861, 339, 374, Terms.TOPICS[job.topic].title, 21)
	_amount(861, 382, 374, "Award", job.award_mcr, UI.SEA)
	_amount(861, 415, 374, "In escrow", job.escrow_mcr, UI.SUN)
	_rule(861, 439, 374)
	if job.status == "open" and job.deadline_s >= 0.0:
		var length: float = job.deadline_s - job.accepted_s
		var left: float = maxf(0.0, job.deadline_s - _view.clock_s)
		_text(861, 476, 374, _duration(left) + " remaining", 17, UI.SUN)
		Charts.progress(self, Rect2(861, 495, 374, 8), 1.0 - left / length if length > 0 else 1.0, UI.SUN)
	elif job.status == "open":
		_text(861, 483, 374, "Open until completed or cancelled.", 16, UI.SUB)
	else:
		_text(861, 483, 374, "Closed at T+ " + UI.clock(job.settled_s), 16, color)
	_paragraph(861, 540, 372, job.reason, 3, UI.TEXT)
	if job.evidence:
		_text(861, 619, 374, "Source   " + job.evidence.id, 15, UI.SUB)
	elif job.status == "open":
		_text(861, 619, 374, "Cancellation releases the full reserve.", 14, UI.SUB)


func _draw_procurement() -> void:
	_text(387, 257, 419, "Shipyard estimate", 21)
	_text(387, 296, 419, _world.draft.name, 19, UI.SEA)
	var price: Dictionary = _view.draft
	if price:
		_breakdown(387, 315, 419, 32)
		_rule(387, 509, 419)
		_amount(387, 542, 419, "Immediate build", price.instant_mcr)
		_amount(387, 574, 419, "Scheduled build", price.standard_mcr, UI.SEA)
		_text(387, 613, 419, "Ready in %s   •   Save %s cr" % [_duration(price.lead_s), Terms.credits(price.rush_mcr)], 16, UI.SUN)
	else:
		_paragraph(387, 342, 418, "Finish the stage stack in Shipyard for a build estimate.", 2, UI.SUB)
	_text(861, 257, 277, "Build orders", 21)
	if not _order_id:
		Charts.compass(self, Vector2(1048, 376))
		_text(861, 501, 374, "No builds reserved", 22, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
		_paragraph(878, 548, 343, "Reserve this draft or launch immediately from the shipyard. A reservation keeps a copy of the exact design.", 4, UI.SUB)
		return
	var order: Dictionary = _view.orders[_order_id]
	var color := _color(order.status)
	_text(861, 302, 212, order.id, 15, UI.SUB)
	_text(1069, 302, 166, "●   " + order.status.capitalize(), 15, color, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(861, 339, 374, order.design.name, 22)
	_text(861, 376, 374, "%d stages   •   %s" % [order.design.stages.size(),
		Terms.Yard.CARGO[order.design.cargo_id].name], 16, UI.SUB)
	_amount(861, 413, 374, "Build price", order.cost_mcr)
	_rule(861, 439, 374)
	var left: float = maxf(0.0, order.ready_s - _view.clock_s)
	if order.status in ["building", "ready"]:
		var lead: float = Terms.quote(order.design).lead_s
		_text(861, 476, 374, _duration(left) + " remaining" if left else "Available on deck", 17, color)
		Charts.progress(self, Rect2(861, 495, 374, 8), 1.0 - left / lead, color)
		_paragraph(861, 541, 374, "Collect once ready. With auto enrollment on, a matching new ship can use this reservation. Cancel for a full refund.", 4, UI.SUB)
	else:
		var copy: String = "Collected by " + order.ship.capitalize() if order.ship else "Reservation refunded."
		_text(861, 487, 374, copy, 18, color)
		_paragraph(861, 540, 374, "Check the timeline for the original reservation and final charge.", 3, UI.SUB)


func _draw_accounts() -> void:
	_text(387, 257, 419, "Operating statement", 21)
	_amount(387, 297, 419, "Opening capital", _view.capital_mcr)
	_amount(387, 328, 419, "Services earned", _view.earned_mcr)
	_amount(387, 359, 419, "Hull rebates", _view.rebates_mcr)
	_amount(387, 390, 419, "Credit outstanding", _view.debt_mcr)
	_amount(387, 421, 419, "Orders and builds", -_view.spent_mcr - _view.committed_mcr)
	_rule(387, 438, 419)
	_amount(387, 469, 419, "Operating cash", _view.cash_mcr, UI.RED if _view.cash_mcr < 0 else UI.SEA)
	_text(387, 527, 419, "Bridge credit   /   amount in credits", 16)
	_text(387, 618, 419, "Interest free. Repay from operating cash.", 15, UI.SUB)
	_text(861, 257, 374, "Capsule inspection", 21)
	if not _view.asset:
		_paragraph(861, 336, 370, "Enroll a vessel under Services or order a new ship to qualify for a hull warranty.", 4, UI.SUB)
		return
	_text(861, 302, 374, _view.asset.tag.capitalize() + "   •   " + _view.asset.name, 18, UI.SEA)
	_amount(861, 344, 374, "Commissioned cost", _view.asset.cost_mcr)
	_rule(861, 369, 374)
	if _view.inspection:
		var hull: Dictionary = _view.inspection
		_amount(861, 410, 374, "Warranty", hull.allowance_mcr)
		_amount(861, 445, 374, "Transport", -hull.transport_mcr)
		_amount(861, 480, 374, "Touchdown wear", -hull.wear_mcr)
		_amount(861, 527, 374, "Rebate", hull.rebate_mcr, UI.SEA)
		_paragraph(861, 573, 374, "Inspection pays once per capsule. You keep the vehicle.", 3, UI.SUB)
	elif _view.asset.recovered:
		_paragraph(861, 428, 369, "Warranty settled. The hull stays with your fleet. Review the inspection receipt in Timeline.", 4, UI.SUB)
	else:
		_paragraph(861, 428, 369, "After an orbital return, inspect a safely landed hull on Vela. The warranty covers part of its cost after transport and wear.", 5, UI.SUB)


func _draw_timeline() -> void:
	_panel(366, 487)
	_panel(866, 390)
	_text(387, 257, 211, "Account timeline", 21)
	_text(598, 256, 137, "%d / %d" % [_entry, _view.journal.size()], 15, UI.SUB, HORIZONTAL_ALIGNMENT_RIGHT)
	var line: Dictionary = _view.journal[_entry - 1]
	_text(887, 257, 348, "Receipt   /   #%d" % _entry, 21)
	_text(887, 297, 348, line.id, 16, UI.SEA)
	_text(887, 333, 348, line.title, 19)
	_text(887, 365, 348, "T+ %s    %s" % [UI.clock(line.epoch_s), line.ship.capitalize()], 15, UI.SUB)
	_rule(887, 389, 348)
	_amount(887, 423, 348, "Cash change", line.change_mcr, UI.SUN if line.change_mcr < 0 else UI.SEA)
	_amount(887, 455, 348, "Balance after", line.after_mcr)
	_amount(887, 487, 348, "Builds held", line.committed_mcr)
	_amount(887, 519, 348, "Sponsor escrow", line.escrow_mcr)
	_amount(887, 551, 348, "Outstanding", line.debt_mcr)
	_rule(887, 575, 348)
	var proof: Dictionary = line.details
	if proof.has("issuer"):
		_text(887, 605, 348, proof.issuer, 15, UI.SEA)
		_paragraph(887, 632, 348, proof.reason, 2, UI.SUB)
		if proof.evidence:
			_text(887, 684, 348, "Source   " + proof.evidence.id, 15, UI.SEA)
	elif line.kind == "inspect":
		_text(887, 614, 348, "Touchdown   %.2f m/s" % proof.impact_mps, 16, UI.SUB)
		_text(887, 654, 348, "Source   " + proof.source, 15, UI.SEA)
	elif line.kind == "order":
		_text(887, 614, 348, "Ready   T+ " + UI.clock(proof.ready_s), 16, UI.SUB)
	elif line.kind == "collect":
		_text(887, 614, 348, "Reservation   " + proof.order, 16, UI.SUB)
	elif line.kind == "milestone":
		_text(887, 614, 348, "Verified from " + proof.origin + " records.", 16, UI.SUB)


func _footer() -> void:
	draw_style_box(UI.box(Color("102539"), 9, UI.EDGE), Rect2(24, 728, 1232, 50))
	var hint := "Optional service program. Leave this page to continue in the sandbox."
	if _view.started:
		hint = "Freight payments stay in the Exchange. Sponsors pay only for verified flight milestones."
		if _view.cash_mcr < 0:
			hint = "Cash shortfall. Draw credit in Accounts or complete a service. You can still fly."
	_text(44, 759, 914, _notice if _notice else hint, 15, (UI.RED if _error else UI.SEA) if _notice else UI.SUB)
	var count: int = _view.jobs.values().filter(func(j): return j.status == "open").size()
	var summary := "%d active   •   %d entries" % [count, _view.journal.size()] if _view.started else "Sandbox active"
	_text(969, 759, 267, summary, 15, UI.SUB, HORIZONTAL_ALIGNMENT_RIGHT)

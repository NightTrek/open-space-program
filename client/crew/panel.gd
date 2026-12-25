extends Control
## A host-owned roster. The screen emits intent and reads the resulting ledger.
const UI = preload("res://client/program/palette.gd")
const Portrait = preload("res://client/crew/portrait.gd")
const Roster = preload("res://core/crew/roster.gd")
const Crew = Roster.Catalog
const DEEP := Color("10283c")
const CURRENT := Color("174653")
const LOG_ROWS := 4
const KEYS := {KEY_B: "Board", KEY_P: "Pilot", KEY_E: "Eva", KEY_H: "Hatch",
	KEY_T: "Transfer", KEY_R: "Rescue", KEY_LEFT: "Prev", KEY_RIGHT: "Next"}
const EVENTS := {"board": "Boarded", "disembark": "Returned to", "pilot": "Took controls",
	"relieve": "Remote control", "eva": "Left the hatch", "field": "Field EVA", "return": "Back aboard",
	"walk": "On foot", "rover": "Rover", "transfer": "Seat held", "complete": "Transferred",
	"cancel": "Seat released", "distress": "Called for help", "rescue": "Rescued", "assist": "Rescued",
	"open": "Hatch open", "close": "Hatch closed", "take": "Collected", "stow": "Stowed",
	"launch": "Departed", "land": "Touched down", "monitor": "Suit monitoring changed",
	"refill": "Suit serviced", "reserve": "Reserve exhausted"}
signal command(action: String, person_id: String, target_tag: String, item_id: String)
signal desk()

var member := "nara"
var target := ""
var item := "kit"
var history_page := 0
var _roster: Roster
var _context := {}
var _host_choice := ""
var _places: Array = []
var _history: Array = []
var _buttons := {}
var _labels := {}
var _faces := {}
var _portrait := Portrait.new()
var _notice := ""


func _ready() -> void:
	size = Vector2(1280, 800)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := ColorRect.new()
	bg.position = Vector2(0, 72)
	bg.size = Vector2(1280, 728)
	bg.color = UI.DARK
	bg.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(bg)
	UI.text(self, Rect2(24, 87, 330, 48), "Crew manifest", 28)
	_label("Summary", Rect2(353, 93, 707, 38), 16, UI.SUB, true)
	_button("Desk", Rect2(1094, 91, 164, 40), "Program desk")
	_list()
	_profile()
	_assignment()
	_refresh()


func _button(id: String, rect: Rect2, copy: String, font := 15) -> Button:
	var b := UI.button(self, id, rect, copy, _act.bind(id), false, font)
	_buttons[id] = b
	return b


func _label(id: String, rect: Rect2, font := 15, color := UI.TEXT, right := false) -> Label:
	var n := UI.text(self, rect, "", font, color, right)
	n.name = id
	_labels[id] = n
	return n


func _list() -> void:
	UI.panel(self, Rect2(22, 151, 305, 626), UI.PANEL)
	UI.text(self, Rect2(40, 166, 152, 30), "Flight team", 19)
	_label("TeamCount", Rect2(201, 168, 105, 26), 14, UI.SUB, true)
	for i in Crew.PROFILES.size():
		var id: String = Crew.PROFILES.keys()[i]
		var y := 210 + 92 * i
		var b := _button("Crew%d" % i, Rect2(35, y, 279, 84), "")
		b.tooltip_text = Crew.PROFILES[id].name
		var face := Portrait.new()
		face.position = Vector2(45, y + 9)
		face.size = Vector2(62, 66)
		face.present(id, false)
		add_child(face)
		_faces[id] = face
		UI.text(self, Rect2(119, y + 5, 184, 26), Crew.PROFILES[id].name, 17)
		UI.text(self, Rect2(119, y + 29, 184, 22), Crew.PROFILES[id].specialty, 13, UI.SUB)
		_label("Place%d" % i, Rect2(119, y + 52, 184, 22), 14, UI.SEA)


func _profile() -> void:
	UI.panel(self, Rect2(343, 151, 435, 379), UI.PANEL)
	_portrait.position = Vector2(359, 167)
	_portrait.size = Vector2(168, 180)
	add_child(_portrait)
	_label("Name", Rect2(545, 165, 217, 38), 23)
	_label("Call", Rect2(546, 204, 216, 26), 14, UI.SEA)
	_label("Bio", Rect2(546, 236, 214, 87), 14, UI.SUB).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label("Skill", Rect2(546, 318, 215, 25), 14, UI.SUN)
	_label("Here", Rect2(361, 356, 265, 26), 16, UI.SEA)
	_label("Mass", Rect2(622, 356, 139, 26), 16, UI.TEXT, true)
	_label("Manifest", Rect2(361, 384, 399, 24), 14, UI.SUB)
	for row in 3:
		var x := 361 + row * 137
		UI.text(self, Rect2(x, 417, 124, 22), ["Flight time", "EVA time", "Rescues led"][row], 14, UI.SUB)
		_label(["FlightTime", "EvaTime", "Assists"][row], Rect2(x, 438, 129, 26), 17)
	_button("Monitor", Rect2(360, 478, 129, 36), "Suit monitor", 14)
	_label("Supply", Rect2(493, 479, 172, 34), 14, UI.SUN).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button("Refill", Rect2(671, 478, 90, 36), "Refill", 14)
	UI.panel(self, Rect2(343, 545, 435, 232), UI.PANEL)
	UI.text(self, Rect2(361, 557, 185, 34), "Personal log", 19)
	_label("Page", Rect2(503, 559, 161, 30), 14, UI.SUB, true)
	_button("LogPrev", Rect2(681, 557, 36, 34), "‹", 22).tooltip_text = "Older activity"
	_button("LogNext", Rect2(725, 557, 36, 34), "›", 22).tooltip_text = "Newer activity"
	for i in LOG_ROWS:
		var y := 603 + 40 * i
		_label("Time%d" % i, Rect2(361, y, 106, 30), 14, UI.SEA)
		_label("Action%d" % i, Rect2(466, y, 295, 30), 14)


func _assignment() -> void:
	UI.panel(self, Rect2(794, 151, 464, 626), UI.PANEL)
	UI.text(self, Rect2(813, 166, 177, 29), "Destination", 19)
	_label("Access", Rect2(989, 167, 251, 29), 14, UI.SEA, true)
	_button("Prev", Rect2(813, 205, 43, 41), "‹", 23).tooltip_text = "Previous destination · Left"
	_button("Next", Rect2(1196, 205, 43, 41), "›", 23).tooltip_text = "Next destination · Right"
	_label("Destination", Rect2(862, 205, 326, 41), 19).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label("Aboard", Rect2(813, 254, 426, 28), 14, UI.SUB)
	var rows := [
		[["Board", "Board", "Board at this hatch · B"], ["Pilot", "Assign pilot", "Take controls · P"],
			["Relieve", "Go remote", "Relieve the current pilot"]],
		[["Eva", "Start EVA", "Exit at the moving hatch · E"], ["Distress", "Call for help", "Send a local rescue call"],
			["Rescue", "Rescue", "Recover through a connected vehicle · R"]],
		[["Transfer", "Hold seat", "Reserve a transfer · T"], ["Complete", "Complete", "Complete the reserved transfer"],
			["Cancel", "Cancel", "Release the reserved seat"]],
		[["Disembark", "Disembark", "Return to the current port"], ["Hatch", "Close hatch", "Operate the selected hatch · H"]]]
	for row in rows.size():
		for col in rows[row].size():
			var cell: Array = rows[row][col]
			var width := 137 if row != 3 else 209
			var x: int = 813 + col * (145 if row != 3 else 217)
			_button(cell[0], Rect2(x, 291 + row * 45, width, 38), cell[1], 14).tooltip_text = cell[2]
	UI.text(self, Rect2(813, 477, 190, 31), "Equipment", 19)
	_label("Tools", Rect2(1002, 478, 237, 28), 14, UI.SUB, true)
	for i in Crew.STORES.size():
		var x := 813 + 217 * (i % 2)
		var y := 515 + 62 * floori(i / 2.0)
		_button("Gear%d" % i, Rect2(x, y, 209, 55), "")
		var gear: Dictionary = Crew.STORES.values()[i]
		UI.text(self, Rect2(x + 10, y + 4, 142, 23), gear.name, 14)
		UI.text(self, Rect2(x + 141, y + 4, 58, 23), "%.0f kg" % gear.kg, 13, UI.SUN, true)
		_label("Holder%d" % i, Rect2(x + 10, y + 27, 187, 22), 13, UI.SUB)
	_button("Take", Rect2(813, 642, 209, 37), "Take item")
	_button("Stow", Rect2(1030, 642, 209, 37), "Stow item")
	var note := _label("Notice", Rect2(814, 688, 424, 74), 15, UI.SEA)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func present(roster: Roster, context: Dictionary, selected_tag := "") -> void:
	var first := _roster == null
	_roster = roster
	_context = context
	_places = []
	for kind in ["ship", "aircraft", "station", "base"]:
		for tag in context.vessels:
			if context.vessels[tag].kind == kind:
				_places.append(tag)
	if selected_tag.is_empty():
		selected_tag = context.get("selected", "")
	if first or not _places.has(target) or _host_choice != selected_tag:
		target = selected_tag if _places.has(selected_tag) else "cairn"
	_host_choice = selected_tag
	if first and not roster.state.pending.is_empty():
		var waiting: Array = roster.state.pending.keys()
		waiting.sort()
		member = waiting[0]
		target = roster.state.pending[member].target
	_refresh()


func set_notice(message: String) -> void:
	_notice = message
	_refresh()


func _act(id: String) -> void:
	if not is_visible_in_tree() or not _roster:
		return
	_notice = ""
	if id.begins_with("Crew"):
		member = Crew.PROFILES.keys()[int(id.substr(4))]
		history_page = 0
	elif id.begins_with("Gear"):
		item = Crew.STORES.keys()[int(id.substr(4))]
	elif id == "Prev" or id == "Next":
		var delta := 1 if id == "Next" else -1
		target = _places[posmod(_places.find(target) + delta, _places.size())]
	elif id == "LogPrev" or id == "LogNext":
		history_page += 1 if id == "LogPrev" else -1
	elif id == "Desk":
		desk.emit()
		return
	else:
		history_page = 0
		command.emit(id.to_lower(), member, target, item)
		return
	_refresh()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	if not is_visible_in_tree() or not _roster or not event.pressed or event.echo:
		return
	if event.ctrl_pressed or event.meta_pressed or event.alt_pressed:
		return
	if event.keycode in [KEY_UP, KEY_DOWN]:
		var delta := 1 if event.keycode == KEY_DOWN else -1
		_act("Crew%d" % posmod(Crew.PROFILES.keys().find(member) + delta, Crew.PROFILES.size()))
	elif KEYS.has(event.keycode):
		_act(KEYS[event.keycode])
	else:
		return
	get_viewport().set_input_as_handled()


func _place(tag: String) -> String:
	if tag.begins_with("field/"):
		return "Skein"
	if tag.begins_with("eva/"):
		return "Outside"
	return _context.vessels.get(tag, {}).get("name", tag.capitalize())


func _who(id: String) -> String:
	var p: Dictionary = _roster.state.people[id]
	if p.distress:
		return "Rescue call   ·   " + _place(p.bay)
	if p.outside.get("kind") == "field":
		return "Skein   ·   " + p.outside.mode.to_upper()
	if not p.outside.is_empty():
		return "EVA   ·   " + _place(p.bay)
	return ("Pilot   ·   " if p.pilot else "") + _place(p.bay)


func _team() -> void:
	var aboard := 0
	var outside := 0
	for i in Crew.PROFILES.size():
		var id: String = Crew.PROFILES.keys()[i]
		var actor: Dictionary = _roster.state.people[id]
		var exterior: bool = not actor.outside.is_empty()
		_faces[id].present(id, exterior)
		UI.paint(_buttons["Crew%d" % i], CURRENT if id == member else DEEP)
		var location: Label = _labels["Place%d" % i]
		location.text = _who(id)
		location.add_theme_color_override("font_color", UI.RED if actor.distress else UI.SUN if exterior else UI.SEA)
		if exterior:
			outside += 1
		elif _context.vessels[actor.bay].kind != "base":
			aboard += 1
	_labels.TeamCount.text = "%d crew" % Crew.PROFILES.size()
	_labels.Summary.text = "%d aboard     ·     %d outside     ·     %s" % [aboard, outside, UI.clock(_context.clock_s)]


func _activity(e: Dictionary) -> String:
	var label: String = EVENTS.get(e.action, e.action.capitalize())
	match e.action:
		"take", "stow": return label + "   ·   " + Crew.STORES[e.item].name
		"assist": return label + "   ·   " + Crew.PROFILES[e.detail].name
		"eva", "field": return label + "   ·   " + _place(e.source)
		"monitor", "reserve": return label
	return label + "   ·   " + _place(e.target)


func _log() -> void:
	_history = _roster.state.log.filter(func(e): return e.person == member)
	var pages := maxi(1, ceili(float(_history.size()) / LOG_ROWS))
	history_page = clampi(history_page, 0, pages - 1)
	_labels.Page.text = "%d / %d" % [history_page + 1, pages]
	for i in LOG_ROWS:
		var index := _history.size() - 1 - history_page * LOG_ROWS - i
		var label: Label = _labels["Action%d" % i]
		var time: Label = _labels["Time%d" % i]
		if index >= 0:
			var e: Dictionary = _history[index]
			time.text = UI.clock(e.time)
			label.text = _activity(e)
		else:
			time.text = "On file" if i == 0 else ""
			label.text = "Ready at Cairn" if i == 0 else ""


func _details(p: Dictionary) -> void:
	_portrait.present(member, not p.outside.is_empty())
	_labels.Name.text = p.name
	_labels.Call.text = "%s   /   %s" % [p.call, p.specialty]
	_labels.Bio.text = p.bio
	_labels.Skill.text = "%s   ·   %d h training" % [p.skill, p.hours]
	_labels.Here.text = _who(member)
	_labels.Mass.text = "%.1f kg" % _roster.person_mass_kg(member)
	_labels.Manifest.text = "Body  %.0f kg      Suit  %.0f kg      Tools  %.0f kg" % [
		p.body_kg, p.suit_kg, _roster.person_mass_kg(member) - p.body_kg - p.suit_kg]
	_labels.FlightTime.text = UI.clock(p.flight_s)
	_labels.EvaTime.text = UI.clock(p.eva_s)
	_labels.Assists.text = str(p.rescues)
	_buttons.Monitor.text = "Monitor on" if _roster.state.monitor else "Monitor off"
	_labels.Supply.text = "Suit   " + UI.clock(_roster.reserve_s(member))
	UI.paint(_buttons.Monitor, CURRENT if _roster.state.monitor else UI.EDGE)


func _hint(p: Dictionary) -> String:
	if not _notice.is_empty():
		return _notice
	if _roster.state.pending.has(member):
		return "Seat held on %s. Complete the transfer or cancel to stay aboard." % _place(_roster.state.pending[member].target)
	if p.distress:
		return "Rescue call from %s. Select a connected vehicle with an open hatch, then choose Rescue." % p.call
	if p.outside.get("kind") == "field":
		return "Skein field operation   ·   %.1f kg of samples in hand. Board through the surface controls." % p.outside.sample_kg
	if not p.outside.is_empty():
		return "Tethered to %s. Board here or select a connected vehicle for rescue." % _place(p.bay)
	if _context.vessels[p.bay].kind == "base":
		return "Take equipment before boarding. Once aboard, assign a pilot or fly remotely."
	if p.bay != target:
		return "Hold a seat at the destination, then choose Complete to move crew and carried tools together."
	return "Select Start EVA for a tethered spacewalk. Stowed equipment stays inside."


func _actions(p: Dictionary) -> void:
	var bay: Dictionary = _context.vessels[target]
	var pilot := _roster.pilot(target)
	var open := _roster.access(target, _context)
	var connected := _roster.connected(p.bay, target, _context)
	var held: bool = _roster.state.pending.has(member)
	_labels.Destination.text = bay.name
	_labels.Access.text = "Hatch closed" if not open else "Connected" if connected else "No connection"
	_labels.Access.add_theme_color_override("font_color", UI.SEA if open and connected else UI.SUN)
	var role: String = "Remote" if pilot.is_empty() else _roster.state.people[pilot].call + " at controls"
	if bay.kind in ["station", "base"]:
		role = bay.kind.capitalize()
	_labels.Aboard.text = "%s   ·   %s   ·   %.1f kg crew and gear" % [bay.phase.capitalize(), role, _roster.mass_kg(target)]
	_buttons.Hatch.text = "Open hatch" if _roster.state.closed.has(target) else "Close hatch"
	var available: bool = connected and open and not held and not p.distress
	var aboard: bool = _context.vessels[p.bay].kind in ["ship", "aircraft"]
	var can_move: bool = available and p.bay != target and p.outside.is_empty() and _roster.access(p.bay, _context)
	var board: bool = (can_move and not aboard) or (available and p.outside.get("kind") == "tether" and p.bay == target)
	UI.paint(_buttons.Board, UI.SEA if board else UI.EDGE, UI.DARK if board else UI.TEXT)
	UI.paint(_buttons.Transfer, UI.SEA if can_move and aboard else UI.EDGE, UI.DARK if can_move and aboard else UI.TEXT)
	UI.paint(_buttons.Complete, UI.SEA if held else UI.EDGE, UI.DARK if held else UI.TEXT)
	UI.paint(_buttons.Distress, Color("492a26"), UI.RED)
	UI.paint(_buttons.Rescue, UI.SUN if p.distress else UI.EDGE, UI.DARK if p.distress else UI.TEXT)
	_labels.Tools.text = "%.0f kg carried" % (_roster.person_mass_kg(member) - p.body_kg - p.suit_kg)
	for i in Crew.STORES.size():
		var key: String = Crew.STORES.keys()[i]
		var gear: Dictionary = _roster.state.gear[key]
		var owner: String = _place(gear.bay) if gear.holder.is_empty() else _roster.state.people[gear.holder].name
		_labels["Holder%d" % i].text = owner
		UI.paint(_buttons["Gear%d" % i], CURRENT if key == item else DEEP)
	_labels.Notice.text = _hint(p)
	_labels.Notice.add_theme_color_override("font_color", UI.SUN if not _notice.is_empty() else UI.SEA)


func _refresh() -> void:
	if not is_node_ready() or not _roster or not _context.get("vessels", {}).has(target):
		return
	var actor: Dictionary = _roster.state.people[member]
	_team()
	_details(actor)
	_actions(actor)
	_log()

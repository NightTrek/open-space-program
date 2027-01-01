extends Control
## Keyboard-accessible controls sit beside the interactive camera.
const UI = preload("res://client/program/palette.gd")
const Inputs = preload("res://client/controls/inputs.gd")
const Ruler = preload("res://client/maneuvers/ruler.gd")
const Titles = preload("res://client/projection/legend.gd")
const F = preload("res://core/rigid/frame.gd")
const IDS := ["Epoch","Forward","Outward","Normal"]
const FIELDS := ["epoch_s","forward_mps","outward_mps","normal_mps"]
const TABS := ["Burn","Target","Results"]
const TAB_HELP := ["Edit the burn schedule.", "Review a transfer.", "Inspect delivered impulse and propellant use."]
const COLUMNS := [890,1013,1136]
var desk
var ruler := Ruler.new()
var buttons := {}
var fields := {}
var pages := {}
var labels := {}
var current := ""
var nodes: OptionButton
var peers: OptionButton
var outcomes: OptionButton
var _history := -1
var _epoch_edit := {}
# A saved time can be an exact integer beyond binary64's consecutive range.
var _epoch_s: Variant = NAN
var _epoch_label := ""
var _epoch_loads := 0
var _epoch_redo := false
var _horizon_label := ""
var _horizon_s := 0.0
var _horizon_loads := 0
var _horizon_redo := false
var _editing_during_work := false
var _fit_after_edit := ""


func _label(parent: Control, id: String, rect: Rect2, copy := "", px := 14, color := UI.SUB, right := false) -> Label:
	var label := UI.text(parent,rect,copy,px,color,right)
	if id:
		labels[id] = label
	return label


func _button(parent: Control, id: String, rect: Rect2, copy: String, action: Callable, accent := false, px := 15) -> void:
	buttons[id] = UI.button(parent,id,rect,copy,action,accent,px)


func _help(button: Button, detail: String) -> void:
	button.tooltip_text = detail
	button.accessibility_description = detail


func _primary(button: Button, active: bool) -> void:
	var fill := UI.PRIMARY if active else UI.EDGE
	var normal := button.get_theme_stylebox("normal") as StyleBoxFlat
	if normal.bg_color != fill:
		UI.paint(button, fill, UI.DARK if active else UI.TEXT)


func _field(parent: Control, id: String, rect: Rect2, initial := "") -> LineEdit:
	var box := Inputs.field(parent,id,rect,"Seconds" if not id in IDS else "0",initial)
	fields[id] = box
	return box


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	var fill := ColorRect.new()
	fill.size = size
	fill.color = UI.DARK
	fill.mouse_filter = MOUSE_FILTER_IGNORE
	fill.z_index = -1
	add_child(fill)
	UI.panel(self,Rect2(14,9,1252,50),UI.PANEL)
	UI.panel(self,Rect2(876,68,390,642),UI.PANEL)
	UI.panel(self,Rect2(14,577,850,133),UI.PANEL)
	_button(self,"Return",Rect2(23,16,101,36),"‹  Flight",func():desk.back.emit())
	_label(self,"",Rect2(143,15,162,36),"Burn planner",22,UI.TEXT)
	_label(self,"ship",Rect2(309,15,214,36),"",17,UI.SEA)
	_label(self,"clock",Rect2(530,15,148,36),"",16,UI.TEXT)
	_button(self,"View",Rect2(684,16,107,36),"Orbit",_view)
	_button(self,"Fit",Rect2(799,16,56,36),"Fit",_fit)
	_label(self,"status",Rect2(888,15,361,36),"",16,UI.SEA,true)
	for i in TABS.size():
		var id: String = TABS[i]
		_button(self,id,Rect2(COLUMNS[i],82,116,36),id,tab.bind(id))
		buttons[id].toggle_mode = true
		var mark := ColorRect.new()
		mark.name = "Selection"
		mark.position = Vector2(14, 30)
		mark.size = Vector2(88, 2)
		mark.color = UI.LIME
		mark.mouse_filter = MOUSE_FILTER_IGNORE
		buttons[id].add_child(mark)
		var page := Control.new()
		page.size = size
		page.mouse_filter = MOUSE_FILTER_IGNORE
		pages[id] = page
		add_child(page)
	_burn(pages.Burn)
	_target(pages.Target)
	_results(pages.Results)
	for y in [413,499,579]:
		var bar := ColorRect.new()
		bar.mouse_filter = MOUSE_FILTER_IGNORE
		bar.position = Vector2(890,y)
		bar.size = Vector2(362,1)
		bar.color = UI.EDGE
		add_child(bar)
	_summary()
	_time_controls()
	tab("Burn")


func _burn(page: Control) -> void:
	nodes = Inputs.picker(page,"Schedule",Rect2(890,130,236,36),[],_pick)
	nodes.get_popup().visibility_changed.connect(_place_picker.bind(nodes))
	_button(page,"NewBurn",Rect2(1134,130,118,36),"+ New burn",func():desk.new_burn())
	var titles := ["Epoch   ·   T+ s","P   Tangential   m/s","R   Outward   m/s","N   Normal   m/s"]
	var hints := ["Absolute seconds on this vessel’s clock","Positive along the local horizontal velocity",
		"Positive radially away from the central body","Positive along position × velocity"]
	for i in IDS.size():
		var top := 176+40*i
		var tint: Color = UI.TEXT if i==0 else desk.plot.TINT[i-1]
		_label(page,"",Rect2(891,top,168,34),titles[i],15,tint)
		var field := _field(page,IDS[i],Rect2(1062,top,190,34))
		field.tooltip_text = hints[i]
		if IDS[i]=="Epoch":
			field.gui_input.connect(_watch_epoch)
		field.text_changed.connect(_field_changed.bind(IDS[i]))
		field.text_submitted.connect(func(_value): desk.apply())
	_button(page,"Apply",Rect2(890,341,145,37),"Add burn",desk.apply,true)
	_button(page,"Remove",Rect2(1043,341,105,37),"Remove",func():desk.send("remove",{"id":desk.selected_id}))
	_button(page,"Discard",buttons.Remove.get_rect(),"Discard",desk.discard_draft)
	_help(buttons.Discard, "Discard this unscheduled draft and reset the burn fields. No scheduled burns change.")
	buttons.Discard.hide()
	_button(page,"Undo",Rect2(1156,341,96,37),"Undo",func():desk.send("undo"))
	_label(page,"delta",Rect2(891,383,258,25),"",14,UI.TEXT)
	_button(page,"Clear",Rect2(1156,383,96,26),"Clear all",func():desk.send("clear"),false,13)
	buttons.Clear.tooltip_text = "Remove all scheduled burns. Undo restores the previous schedule."


func _target(page: Control) -> void:
	peers = Inputs.picker(page,"Companion",Rect2(890,130,362,36),[],desk.choose_peer)
	peers.get_popup().visibility_changed.connect(_place_picker.bind(peers))
	_label(page,"depart_label",Rect2(891,175,166,35),"Departure   ·   T+ s",15,UI.TEXT)
	_label(page,"duration_label",Rect2(891,215,166,35),"Flight time   ·   s",15,UI.TEXT)
	for i in 2:
		var field := _field(page,["Depart","Duration"][i],Rect2(1062,176+i*40,190,34))
		field.text_changed.connect(func(_text): desk.transfer_changed())
	_label(page,"destination",Rect2(891,130,360,36),"",18,UI.SEA)
	_label(page,"record",Rect2(891,175,360,35),"",15,UI.TEXT)
	_label(page,"predicted",Rect2(891,215,360,35),"",15,UI.SUB)
	_button(page,"Dismiss",Rect2(890,262,175,37),"Discard proposal",desk.dismiss_transfer)
	_button(page,"Solve",Rect2(890,262,175,37),"Plot transfer",func():desk.start_work("solve"),true)
	_button(page,"UsePair",Rect2(1073,262,179,37),"Use both burns",func():
		# Delete can change the text before text_changed. Reconcile
		# it on Use, since defocusing to Stop must not start a new job.
		desk.horizon_changed()
		# An incomplete duration still allows the last valid offer.
		if desk.solution:
			desk.send("replace",{"nodes":desk.solution.nodes}))
	_label(page,"near",Rect2(891,302,360,22),"",14,UI.TEXT)
	_label(page,"speed",Rect2(891,324,360,22))
	_label(page,"departure",Rect2(891,346,360,22),"",14,UI.SEA)
	_label(page,"correction",Rect2(891,368,360,22),"",14,UI.SEA)
	_label(page,"arrival",Rect2(891,390,360,22),"",14,UI.SEA)


# Godot can fit a tall list over its button. A stationary release would
# then select a row and could discard an unapplied burn edit.
func _place_picker(picker: OptionButton) -> void:
	var menu := picker.get_popup()
	if not menu.visible or not menu.is_embedded():
		return
	var face := picker.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, picker.size)
	var box := Rect2(menu.position, menu.size)
	if not box.intersects(face):
		return
	var left := floorf(face.position.x) - box.size.x
	var right := ceilf(face.end.x)
	# Keep the same gap as the buttons where the window allows.
	for x in [left - 8.0, right + 8.0, left, right]:
		box.position.x = x
		if get_viewport_rect().encloses(box):
			menu.position = Vector2i(box.position)
			return

	# A long craft name can leave too little room on either side.
	# Let the menu scroll below the button for this opening only.
	var viewport := get_viewport_rect()
	var top := ceili(face.end.y) + 8
	var limit := Vector2i(viewport.end) - Vector2i(0, top)
	var previous := menu.max_size
	menu.popup_hide.connect(menu.set_max_size.bind(previous), CONNECT_ONE_SHOT)
	menu.min_size = menu.min_size.min(limit)
	menu.max_size = limit
	menu.size = menu.size.min(limit)
	menu.position = Vector2i(mini(floori(face.position.x), limit.x - menu.size.x), top)

func _results(page: Control) -> void:
	outcomes = Inputs.picker(page,"Outcomes",Rect2(890,130,362,36),[],func(_index):_progress())
	outcomes.get_popup().visibility_changed.connect(_place_picker.bind(outcomes))
	var keys := ["period","goal","achieved","remaining","spent","direction","cost"]
	var titles := ["Flight clock","Requested Δv","Delivered Δv","Vector residual","Engine Δv","Pointing error","Propellant used"]
	for i in keys.size():
		var y := 178+32*i
		# The clock needs room for two epochs on interplanetary flights.
		var split := 983 if keys[i] == "period" else 1042
		_label(page,"",Rect2(891,y,split-891,28),titles[i])
		_label(page,keys[i],Rect2(split,y,1252-split,28),"",15,UI.TEXT,true)


func _summary() -> void:
	_label(self,"assessment",Rect2(891,418,359,25),"",14,UI.SEA)
	for i in 3:
		var x: int = COLUMNS[i]
		_label(self,"",Rect2(x,447,116,19),["PERIAPSIS","APOAPSIS","INCLINATION"][i],12)
		_label(self,["pe","ap","tilt"][i],Rect2(x,466,118,28),"—",16,UI.TEXT)
	_label(self,"fuel",Rect2(891,505,360,24),"",15,UI.TEXT)
	_label(self,"budget",Rect2(891,529,362,24))
	_label(self,"power",Rect2(891,552,362,24))
	_label(self,"",Rect2(891,585,218,35),"Forecast duration   ·   s",15,UI.TEXT)
	var duration := _field(self,"Horizon",Rect2(1096,585,156,35))
	duration.gui_input.connect(_watch_horizon)
	duration.text_changed.connect(_horizon_changed)
	duration.text_submitted.connect(_submit_horizon)
	duration.editing_toggled.connect(_edit_horizon)
	_button(self,"Preview",Rect2(890,631,177,38),"Rehearse",func():desk.start_work("preview"))
	_button(self,"Arm",Rect2(1075,631,177,38),"Arm schedule",desk.toggle_arm,true)
	_label(self,"guidance",Rect2(891,671,360,38),"",13,UI.TEXT).add_theme_constant_override("line_spacing", 0)


func _time_controls() -> void:
	ruler.position = Vector2(26,583)
	ruler.size = Vector2(826,50)
	ruler.desk = desk
	add_child(ruler)
	_label(self,"hint",Rect2(29,630,819,28),"",14)
	_button(self,"Play",Rect2(28,661,111,36),"Play",func():desk.play_requested.emit(not desk.running),true)
	_button(self,"ToNode",Rect2(147,661,150,36),"To next burn",desk.to_node)
	_label(self,"",Rect2(314,661,71,36),"Step   s",15)
	_field(self,"Interval",Rect2(387,661,110,36),"10")
	_button(self,"Advance",Rect2(505,661,110,36),"Advance",func():desk.advance_by(number("Interval")))
	_label(self,"count",Rect2(624,661,223,36),"",14,UI.TEXT,true)


func _fit() -> void:
	desk.plot.frame_all()
	camera_changed()


func _view() -> void:
	desk.plot.next_view()
	camera_changed()


func camera_changed() -> void:
	buttons.View.text = desk.plot.camera_name()+"  ›"


func tab(id: String) -> void:
	if current==id:
		buttons[id].set_pressed_no_signal(true)
		return
	current = id
	for i in TABS.size():
		var key: String = TABS[i]
		var active: bool = key==id
		pages[key].visible = active
		var button: Button = buttons[key]
		button.set_pressed_no_signal(active)
		button.get_node("Selection").visible = active
		button.accessibility_name = key + (", selected" if active else "")
		_help(button, button.accessibility_name + ". " + TAB_HELP[i])
		UI.paint(button, UI.SELECTED if active else UI.EDGE, UI.LIME if active else UI.TEXT)
	if desk.reading:
		refresh()


func reset(span: float) -> void:
	_history = -1
	horizon(span)
	fields.Depart.text = String.num(desk.reading.now_s+60.0,12)
	fields.Duration.text = String.num(span*0.5,12)
	tab("Burn")
	camera_changed()


func horizon(seconds: float, fit := false) -> void:
	# A partial selection or a caret placed in the text can be
	# the start of an edit. Focus alone may select the entire field.
	var field: LineEdit = fields.Horizon
	var placed := field.get_selected_text() != field.text and (field.has_selection() or field.caret_column < field.text.length())
	if fit and field.is_editing() and (_editing_during_work or placed):
		_fit_after_edit = field.text
		return
	_editing_during_work = false
	_fit_after_edit = ""
	# A generated duration can carry more precision than the field
	# shows. Enter on an untouched value must keep the solved proposal.
	_horizon_s = seconds
	_horizon_label = String.num(seconds,12)
	fields.Horizon.text = _horizon_label
	_horizon_redo = fields.Horizon.has_redo()
	_horizon_loads += 1
	_horizon_loaded.call_deferred()


func _submit_horizon(_text: String) -> void:
	_editing_during_work = false
	_fit_after_edit = ""
	desk.horizon_changed("submit")


func _edit_horizon(active: bool) -> void:
	if active:
		return
	_editing_during_work = false
	# Deletion can change the text before its signal, even if Tab
	# ends the edit in the same frame. Keep that later input.
	var prefix := _fit_after_edit
	_fit_after_edit = ""
	if prefix and prefix == fields.Horizon.text:
		horizon(desk.span_s)


func _horizon_loaded() -> void:
	_horizon_loads -= 1


func _watch_horizon(event: InputEvent) -> void:
	# Focus can select all automatically. A drag or a navigation key
	# can leave the same selection or caret as a focus click.
	var field: LineEdit = fields.Horizon
	if field.is_editing() and desk.working():
		if event is InputEventKey and event.pressed:
			if event.keycode in [KEY_HOME, KEY_END, KEY_LEFT, KEY_RIGHT] or event.is_action_pressed("ui_text_select_all"):
				_editing_during_work = true
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			# Inputs selects all before the focus click. A later click
			# can deliberately put the caret past the final digit.
			if field.get_selected_text() != field.text:
				_editing_during_work = true
		elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT and event.relative.x != 0.0:
			_editing_during_work = true
	if _replacing(field,_horizon_label,event):
		_horizon_label = ""


func _horizon_changed(value: String) -> void:
	var redo: bool = fields.Horizon.has_redo()
	if _horizon_label and value==_horizon_label and (_horizon_loads or redo!=_horizon_redo):
		_horizon_redo = redo
		return
	_horizon_label = ""
	_editing_during_work = desk.working() and fields.Horizon.is_editing()
	_fit_after_edit = ""
	desk.horizon_changed()


static func _long_integer(seconds: Variant) -> bool:
	# At 2^53 a float can no longer distinguish adjacent whole seconds.
	return seconds is int and absf(seconds)>=(1 << 53)


static func epoch_text(seconds: Variant) -> String:
	if _long_integer(seconds):
		return str(seconds)
	if seconds!=0.0 and absf(seconds)<0.005:
		return String.num_scientific(seconds)
	return String.num(seconds,12)


static func _scheduled_time(seconds: Variant) -> String:
	if _long_integer(seconds):
		return "T+%s s"%str(seconds)
	# Half a centisecond is the rounding boundary of both compact captions.
	return "0 < T < 0.005 s" if seconds>0.0 and seconds<0.005 else "T+%.2f s"%seconds


# Notice edits before text_changed, including a paste of the same label.
# Do not consume the event. The LineEdit still owns its undo history.
static func _replacing(field: LineEdit, label: String, event: InputEvent) -> bool:
	if field.text!=label or (event.is_action_pressed("ui_paste") and DisplayServer.clipboard_has()):
		return true
	# A one-character replacement can leave no intermediate text at all.
	return event is InputEventKey and event.pressed and event.unicode>=32 and field.is_editing() \
		and not (event.ctrl_pressed or event.alt_pressed or event.meta_pressed) \
		and field.get_selected_text()==String.chr(event.unicode)


func _watch_epoch(event: InputEvent) -> void:
	if _replacing(fields.Epoch,_epoch_label,event):
		_epoch_label = ""


func _loaded() -> void:
	_epoch_loads -= 1


func _field_changed(value: String, id: String) -> void:
	if id=="Epoch":
		# A late notification from before Add, or undo/redo between two
		# identical loads, leaves the original value intact. Pasting that
		# same text reports the edit before LineEdit changes its history.
		var redo: bool = fields.Epoch.has_redo()
		if _epoch_label and value==_epoch_label and (_epoch_loads or redo!=_epoch_redo):
			_epoch_redo = redo
			return
		_epoch_label = ""
	desk.field_changed()
	_epoch_edit = desk.editing
	_epoch_s = desk.editing.epoch_s


func load_edit() -> void:
	# A velocity handle updates the current row in place. Leave the time
	# field alone, including unfinished input. A pick replaces the row and
	# a timeline drag changes its epoch, even between identical labels.
	if not is_same(_epoch_edit,desk.editing) or not is_same(_epoch_s,desk.editing.epoch_s):
		_epoch_edit = desk.editing
		_epoch_s = desk.editing.epoch_s
		_epoch_label = epoch_text(_epoch_s)
		fields.Epoch.text = _epoch_label
		_epoch_redo = fields.Epoch.has_redo()
		_epoch_loads += 1
		_loaded.call_deferred()
	for i in range(1,IDS.size()):
		fields[IDS[i]].text = String.num(desk.editing[FIELDS[i]],12)


static func _integer_epoch(raw: String) -> Variant:
	# is_valid_int checks syntax only. Keep the existing float parser for
	# values outside the signed range instead of saturating them in to_int.
	var parsed := raw.to_float()
	var digits := raw.trim_prefix("-").trim_prefix("+").lstrip("0")
	var limit := "9223372036854775808" if raw.begins_with("-") else "9223372036854775807"
	if digits.length()>limit.length() or (digits.length()==limit.length() and digits>limit):
		return parsed
	# Preserve ordinary entries and signed zero. Only switch representation
	# when parsing as a float would change the entered whole seconds.
	if not digits or String.num(absf(parsed),0)==digits:
		return parsed
	return raw.to_int()


func number(id: String) -> Variant:
	var raw: String = fields[id].text.strip_edges()
	if id=="Horizon" and _horizon_label and fields.Horizon.text==_horizon_label:
		return _horizon_s
	if id=="Epoch" and _epoch_label and fields.Epoch.text==_epoch_label:
		return _epoch_s
	# Godot also accepts an unfinished exponent such as 1e- as 1.
	if id in ["Epoch","Horizon"] and raw.right(1) in ["e","E","+","-"]:
		return NAN
	if id=="Epoch" and raw.is_valid_int():
		return _integer_epoch(raw)
	return raw.to_float() if raw.is_valid_float() else NAN


func read_edit() -> Dictionary:
	var row := {"id":desk.selected_id if desk.selected_id else "draft"}
	for i in IDS.size():
		var x: Variant = number(IDS[i])
		if not is_finite(x):
			return {}
		row[FIELDS[i]] = x
	return row


func list_peers() -> void:
	peers.clear()
	for i in desk.peers.size():
		peers.add_item("%d    %s"%[i+1,desk.peers[i].state.name])
	if not desk.peers:
		peers.add_item("No companion in flight")
	peers.disabled = desk.peers.is_empty()
	peers.select(maxi(0,desk.peers.find(desk.target)))


func list_nodes() -> void:
	nodes.clear()
	var index := -1
	for i in desk.reading.nodes.size():
		var row: Dictionary = desk.reading.nodes[i]
		var when := _scheduled_time(row.epoch_s)
		var caption := "Burn %02d    ·    %s"%[i+1,when]
		if _long_integer(row.epoch_s):
			nodes.add_item("#%02d · %s"%[i+1,when])
			nodes.get_popup().set_item_tooltip(i,caption)
		else:
			nodes.add_item(caption)
		if row.epoch_s>0.0 and row.epoch_s<0.005:
			nodes.get_popup().set_item_tooltip(i,"T+%s s"%epoch_text(row.epoch_s))
		if row.id==desk.selected_id:
			index = i
	if index<0:
		nodes.add_item("New burn   /   draft")
		index = nodes.item_count-1
	nodes.select(index)


func _pick(index: int) -> void:
	if index<desk.reading.nodes.size():
		desk.pick_node(desk.reading.nodes[index].id)


func _progress() -> void:
	var r: Dictionary = desk.reading
	var flown: int = r.history.size()
	var count := flown+int(not r.progress.is_empty())
	var rebuild := count!=_history
	if rebuild:
		_history = count
		outcomes.clear()
	# A cutoff or a restored flight can change a row without changing the
	# count. Update it in place to keep both the selection and the open menu.
	for index in count:
		var row: Dictionary = r.history[index] if index<flown else r.progress
		var status: String = row.outcome if index<flown else "live"
		if not rebuild:
			var prior: Array = outcomes.get_item_metadata(index)
			if prior[0]==row.id and prior[1]==status:
				continue
		var caption: String = row.id+"    /    "+status
		if rebuild:
			outcomes.add_item(caption)
		else:
			outcomes.set_item_text(index,caption)
		outcomes.set_item_metadata(index,[row.id,status])
	if rebuild:
		if count==0:
			outcomes.add_item("No burns flown yet")
		outcomes.disabled = count==0
		outcomes.select(maxi(0,count-1))
	if count==0:
		for key in ["period","goal","achieved","remaining","spent","direction","cost"]:
			labels[key].text = "—"
		return
	var i := outcomes.selected
	var item: Dictionary = r.history[i] if i<flown else r.progress
	var ignition := "Waiting" if item.started_s<0 else "%.2f s"%item.started_s
	labels.period.text = ignition+"  →  %.2f s"%item.get("ended_s",r.now_s)
	labels.goal.text = "%.3f m/s"%item.goal_mps
	labels.achieved.text = "%.3f m/s"%item.achieved_mps
	labels.remaining.text = "%.4f m/s"%item.left_mps
	labels.spent.text = "%.3f m/s"%item.spent_mps
	labels.direction.text = "%.3f°"%rad_to_deg(item.error_rad)
	labels.cost.text = "%.3f kg"%item.used_kg


func _transfer() -> void:
	var world: bool = desk.solution.has("destination")
	for control in [peers, fields.Depart, fields.Duration, labels.depart_label, labels.duration_label, buttons.Solve]:
		control.visible = not world
	for control in [labels.destination, labels.record, labels.predicted, buttons.Dismiss]:
		control.visible = world
	buttons.UsePair.disabled = not desk.solution or desk.firing()
	var count: int = desk.solution.get("nodes", []).size()
	buttons.UsePair.text = "Use %d burns" % count if count > 2 else "Use both burns"
	var detail := "Replace the schedule with the proposed burns. Undo restores the previous schedule."
	if world and desk.solution.finite:
		detail += "\nThe chart then assumes instant burns. Flight still uses engine thrust over time."
	for i in range(1, count - 1):
		var mid: Dictionary = desk.solution.nodes[i]
		detail += "\nCorrection %d   T+%.2f s    /    %.2f m/s" % [i, mid.epoch_s, _magnitude(mid)]
	_help(buttons.UsePair, detail)
	labels.correction.visible = count > 2
	labels.arrival.position.y = 390 if count > 2 else 368
	if count == 3:
		var mid: Dictionary = desk.solution.nodes[1]
		labels.correction.text = "Correct   T+%.2f s    /    %.2f m/s" % [mid.epoch_s, _magnitude(mid)]
	elif count > 3:
		labels.correction.text = "%d corrections   /   Hover over Use to inspect" % (count - 2)
	if world:
		var plan: Dictionary = desk.solution
		var body: String = plan.destination.capitalize()
		labels.destination.text = "%s   ·   %.1f km capture" % [body, plan.target_altitude_m / 1000.0]
		labels.record.text = "Finite engine trial" if plan.finite else "Instantaneous impulse estimate"
		if count > 2:
			labels.record.text += "    /    %d burns" % count
		labels.predicted.text = "Low   " + Titles.distance(plan.periapsis_m)
		if plan.finite:
			labels.predicted.text += "   /   High   " + Titles.distance(plan.apoapsis_m)
		labels.near.text = "%s   ·   Altitude error   %s" % [body, Titles.distance(plan.distance_m)]
		labels.speed.text = "Speed error   %.4f m/s    ·    Fuel   %.1f kg" % [plan.speed_mps, plan.fuel_kg]
		labels.departure.text = "Depart   T+%.2f s    /    %.2f m/s" % [plan.nodes[0].epoch_s, _magnitude(plan.nodes[0])]
		labels.arrival.text = "Capture   T+%.2f s    /    %.2f m/s" % [plan.nodes.back().epoch_s, _magnitude(plan.nodes.back())]
		return
	buttons.Solve.disabled = not desk.target
	var meet: Dictionary = desk.trace.get("closest",{})
	if desk.solution:
		meet = desk.solution
	labels.near.text = "Closest approach     "+Titles.distance(meet.distance_m) if meet else "Select a companion to compare paths."
	labels.speed.text = "Relative speed    %.3f m/s"%meet.speed_mps if meet else "Keep another vehicle in flight to plot a transfer."
	labels.departure.text = "Choose a departure and flight duration."
	labels.arrival.text = "Adopting both burns replaces the schedule."
	if desk.solution:
		var result := "Velocity match" if desk.solution.converged else "Best intercept"
		labels.near.text = "%s   /   %s miss"%[result,Titles.distance(meet.distance_m)]
		labels.speed.text = "Δv left   %.4f m/s    ·    Fuel   %.1f kg"%[meet.speed_mps,meet.fuel_kg]
		for i in 2:
			var row: Dictionary = desk.solution.nodes[i]
			var key := "departure" if i==0 else "arrival"
			var title := "Depart" if i==0 else "Match"
			labels[key].text = "%s   T+%.2f s    /    %.2f m/s"%[title,row.epoch_s,_magnitude(row)]


func _magnitude(row: Dictionary) -> float:
	return F.norm([row.forward_mps,row.outward_mps,row.normal_mps])


func _totals() -> void:
	var r: Dictionary = desk.reading
	var plan: Dictionary = desk.trace.get("orbit",{})
	var burns: Array = desk.proposed()
	var note: String = desk.forecast_note()
	var status := note if note else "Waiting for a forecast"
	# A rejected Review clears the chart but can leave the last successful
	# trace in memory. Only the live budget still applies.
	var unavailable: bool = desk.plot.result.is_empty() and not desk.trace.is_empty()
	if unavailable:
		plan = {}
	if desk.on_deck():
		plan = {}
		status = "On deck   /   No free trajectory"
	if plan:
		status = "Predicted   /   "+plan.kind
		if desk.physical:
			status = "Rehearsed   /   "+desk.trace.status
		elif desk.running:
			# Play can overtake the first estimate after Use.
			var frozen := "Frozen trial" if desk.trace.get("measured", false) else "Frozen forecast"
			status = frozen + "   /   " + plan.kind
		elif note:
			status = note + "   /   " + plan.kind
		elif desk.trace.get("measured", false):
			status = "Engine trial   /   " + plan.kind
		elif burns and desk.trace.has("measured"):
			status = "Impulse estimate   /   " + plan.kind
		if plan.has("primary"):
			status += "   /   " + plan.primary.capitalize()
		labels.pe.text = Titles.distance(plan.peri_m) if plan.peri_m!=null else "—"
		labels.ap.text = Titles.distance(plan.apo_m) if plan.apo_m!=null else "Open"
		labels.tilt.text = "%.3f°"%plan.inclination_deg if plan.inclination_deg!=null else "—"
	else:
		for key in ["pe","ap","tilt"]:
			labels[key].text = "—"
	var needed := 0.0
	for node in burns:
		needed += r.progress.left_mps if desk.firing() and node.id==r.active_id else _magnitude(node)
	labels.assessment.text = status
	var over: bool = needed>r.available_mps
	if unavailable:
		labels.fuel.text = "Fuel   %.2f kg usable" % r.usable_kg
	else:
		labels.fuel.text = "Fuel   %.2f kg forecast    /    %.2f kg usable"%[desk.trace.get("fuel_kg",0.0),r.usable_kg]
	labels.budget.text = "Plan   %.2f m/s    /    %.2f m/s available"%[needed,r.available_mps]
	labels.budget.add_theme_color_override("font_color",UI.RED if over else UI.SUB)
	labels.power.text = "Thrust   %.1f kN     ·     Wheels   %.1f N·m"%[r.thrust_n/1000.0,r.wheel_nm]


func _guidance(r: Dictionary, active: bool) -> void:
	var stop := "Stop the current forecast. The flight and schedule stay unchanged."
	_help(buttons.Preview, stop if active else "Rehearse the forecast on a copy, including steering and propellant use.")
	_help(buttons.Solve, stop if active else "Plot a transfer to the selected companion on copies of both flights.")
	var pending: bool = desk.dirty or not desk.solution.is_empty()
	var firing: bool = desk.firing()
	var protected_burn: bool = firing and desk.selected_id == r.active_id
	var apply: String = buttons.Apply.text
	var apply_tip := "Choose %s to put this burn on the schedule." % apply
	if protected_burn:
		apply_tip = "Disarm to interrupt the firing burn before changing the schedule."
	elif r.armed and not firing:
		apply_tip += " Applying this change disarms the schedule."
	_help(buttons.Apply, apply_tip)
	_primary(buttons.Apply, not protected_burn and (desk.dirty or not desk.selected_id) and not desk.solution)
	_primary(buttons.UsePair, not desk.solution.is_empty() and not firing)
	_primary(buttons.Solve, not active and not desk.solution)
	_primary(buttons.Arm, r.armed or not pending)

	# A forecast may put another node first. Read the actual next command.
	var first := "No burns scheduled"
	if r.nodes:
		var node: Dictionary = r.nodes.front()
		var state := "Firing" if firing else ("Armed" if r.armed else "First scheduled")
		var format := "%s · %s · %.3f m/s" if _long_integer(node.epoch_s) else "%s   ·   %s   ·   %.3f m/s"
		first = format % [state, _scheduled_time(node.epoch_s), _magnitude(node)]
	var arm := "Arm the scheduled burns only. Guidance takes control when time advances."
	var next := "Arm schedule gives guidance control."
	var page := "Target" if desk.solution else "Burn"
	var action: String = buttons.UsePair.text if desk.solution else apply
	if current != page:
		action = page + " → " + action
	if desk.solution:
		next = "Choose %s to replace the schedule." % action
	elif desk.dirty and desk.selected_id:
		next = "Forecast edit only. Choose %s to apply." % action
	elif desk.dirty:
		next = "Draft in forecast only. Choose %s." % action
	elif not r.nodes:
		next = "Choose %s to schedule this draft." % action
	if firing:
		arm = "Interrupt this burn and record the delivered impulse in Results. Later burns stay scheduled."
		next = "Disarm interrupts this burn and records progress."
	elif r.armed:
		arm = "Disarm before ignition to return control and keep the scheduled burns."
		next = "Choose %s to apply and disarm." % action if pending else "Play or advance to fly. Disarm keeps the schedule."
	elif not r.nodes:
		arm = "Schedule a burn before arming."
	labels.guidance.text = first + "\n" + next
	_help(buttons.Arm, arm + "\n" + first + ("\n" + next if pending and not firing else ""))


func refresh() -> void:
	var r: Dictionary = desk.reading
	if not r:
		return
	labels.ship.text = desk.ship.state.name
	labels.clock.text = "T+%.2f s"%r.now_s
	labels.status.text = r.status
	if r.progress:
		labels.status.text += "    /    %.2f m/s left"%r.progress.left_mps
	buttons.Play.text = "Pause" if desk.running else "Play"
	buttons.Apply.text = "Update burn" if desk.selected_id else "Add burn"
	# Keep a separate button so a pending press cannot change its meaning.
	var discard: bool = desk.can_discard_draft()
	buttons.Discard.disabled = not discard
	buttons.Discard.visible = discard
	buttons.Remove.disabled = not desk.selected_id
	buttons.Remove.visible = not discard
	buttons.Clear.disabled = r.nodes.is_empty()
	buttons.Arm.text = "Disarm" if r.armed else "Arm schedule"
	buttons.Arm.disabled = not r.armed and r.nodes.is_empty()
	buttons.ToNode.disabled = not r.nodes.any(func(node): return node.epoch_s>r.now_s)
	var active: bool = desk.working()
	buttons.Preview.text = "Stop forecast" if active else "Rehearse"
	buttons.Solve.text = "Stop forecast" if active else "Plot transfer"
	labels.delta.text = "Δv    %.3f m/s    ·    "%_magnitude(desk.editing)
	labels.delta.text += "Unapplied" if desk.dirty else ("Scheduled" if desk.selected_id else "Draft")
	labels.count.text = "%d scheduled    /    %d flown"%[r.nodes.size(),r.history.size()]
	labels.hint.text = "Pick a point on the path or time ruler to draft a burn. Drag a tick to move a burn."
	if desk.dirty or desk.selected_id:
		labels.hint.text = "Drag a signed handle to change Δv. Hold Shift for finer steps or Ctrl for larger ones."
	if not desk.solution and (desk.dirty or desk.selected_id):
		if desk.editing.epoch_s>r.now_s+desk.span_s:
			labels.hint.text = "This burn is beyond the forecast. Increase the duration to see its effect."
		elif desk.editing.epoch_s<r.now_s:
			labels.hint.text = "This epoch has passed. An armed schedule will attempt the burn when time advances."
	elif current=="Burn" and not desk.solution and not r.nodes and desk.editing.epoch_s<r.now_s:
		# A coast can overtake the default. Keep Add bound to the displayed time.
		labels.hint.text = "This epoch has passed. Set a future time or choose + New burn for 60 s from now."
	if desk.firing() and desk.selected_id==r.active_id:
		labels.hint.text = "Engine firing. The forecast uses the remaining impulse. Disarm to interrupt this burn."
	if desk.solution:
		var count: int = desk.solution.nodes.size()
		if desk.solution.has("destination") and desk.solution.finite and not desk.firing():
			labels.hint.text = "Accepting %d burns replaces your plan. The chart then assumes instant burns. Undo restores the previous schedule." % count
		else:
			labels.hint.text = "Review the %d burns before replacing your plan. You can edit or undo before arming." % count
	if desk.running:
		labels.hint.text = "The vessel positions are live. Pause for a new forecast."
	if active:
		labels.hint.text = "Computing on a separate flight copy. You can still edit, fly or stop the forecast."
	if desk.warning:
		labels.hint.text = desk.warning
	labels.hint.tooltip_text = labels.hint.text
	labels.hint.add_theme_color_override("font_color",UI.SUN if desk.warning else UI.SUB)
	ruler.queue_redraw()
	_totals()
	if current=="Target" or desk.solution:
		_transfer()
	_guidance(r, active)
	if current=="Results":
		_progress()

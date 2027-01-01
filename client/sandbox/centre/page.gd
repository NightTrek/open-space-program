extends "res://client/sandbox/centre/layout.gd"
const Caption = preload("res://client/controls/caption.gd")
const Roster = preload("res://client/sandbox/centre/roster.gd")
const Fields = preload("res://client/controls/inputs.gd")
const Workshop = preload("res://core/flightline/workshop.gd")

signal resume_requested(scope: Dictionary, instrument: bool)

var _workshop: Workshop
var _seats: Array[Dictionary] = []
var _selected := -1
var _order: Array[Control] = []


func _ready() -> void:
	super()
	destination_requested.connect(_resume)
	hidden.connect(func(): _workshop = null)


func present(workshop: Workshop) -> void:
	_workshop = workshop
	var book := workshop.library
	$Site.text = "Launch from " + Caption.single_line(workshop.launch_site().label) + "…"
	$Site.accessibility_name = $Site.text
	$Vertical.show_design("Vertical bay", book.preview_bay("vertical"), book.bench.bay == "vertical")
	$Horizontal.show_design("Aircraft bay", book.preview_bay("horizontal"), book.bench.bay == "horizontal")
	_list()
	_navigate(book.bench.bay)


func _list() -> void:
	for child in _choices:
		_rows.remove_child(child)
		child.queue_free()
	_choices.clear()
	_selected = -1
	var line := _workshop.line
	_seats = Roster.seats(line)
	var has_seats := not _seats.is_empty()
	_show_fleet(has_seats)
	$Bearing.disabled = not has_seats
	$Resume.disabled = not has_seats
	var count := line.flights.size()
	var released := _seats.size() - count
	$Count.text = "%d %s" % [count, "flight" if count == 1 else "flights"]
	if released:
		$Count.text += "    /    %d released %s" % [released, "stage" if released == 1 else "stages"]
	if not has_seats:
		$Resume.accessibility_name = $Resume.text
		$Bearing.accessibility_name = $Bearing.text
		$Reading.text = "In flight I can point you back to your launch site."
		$Chosen.text = ""
		$Details.text = ""
		_portrait.sight(null)
		return
	var current := 0
	for i in _seats.size():
		var item := Piece.new()
		item.name = "Piece%d" % i
		item.describe(_seats[i])
		item.pressed.connect(_choose.bind(i))
		_rows.add_child(item)
		_choices.append(item)
		if _seats[i].active:
			current = i
	_choose(current)
	_reveal.call_deferred(_choices[current])


func _reveal(item: Control) -> void:
	# On the first visit both the VBox and scroll container still have
	# their initial extents at the first deferred call. Wait for layout.
	await get_tree().process_frame
	if not is_instance_valid(item) or not item.is_visible_in_tree() or item.get_parent() != _rows:
		return
	if _selected >= 0 and item == _choices[_selected] and $Resume.has_focus():
		$Fleet.ensure_control_visible(item)


func _choose(i: int) -> void:
	if i == _selected:
		return
	if _selected >= 0:
		_choices[_selected].mark(false)
	_selected = i
	_choices[i].mark(true)
	var seat := _seats[i]
	var part := "Stage %d" % seat.scope.piece if seat.scope.piece else "Primary"
	$Chosen.text = "Flight %02d    /    %s    ·    %s" % [seat.scope.flight_id, part, Caption.single_line(seat.name)]
	$Details.text = "%.2f t total    ·    %.1f kg propellant" % [seat.mass_kg / 1000.0, seat.fuel_kg]
	$Resume.accessibility_name = "Resume " + $Chosen.text
	$Bearing.accessibility_name = "Open bearing, " + $Chosen.text
	var reading := Roster.inspect(_workshop.line, seat.scope)
	_portrait.sight(reading.get("bearing_rad"))
	$Reading.text = _brief(reading)


func _brief(sample: Dictionary) -> String:
	if not sample:
		return "The fleet has changed. Check the selection."
	if not sample.ok:
		return sample.reason
	if not sample.launch:
		return sample.target_reason + " Try a surface mark."
	if sample.distance_m == 0:
		return "You’re over the launch point. The bearing will appear as you move away."
	var range_text := UI.distance(sample.distance_m)
	if sample.bearing_rad == null:
		return "Launch point " + range_text + " away. No unique bearing."
	var degrees := posmod(roundi(rad_to_deg(sample.bearing_rad)), 360)
	return "Launch point at %03d°    ·    %s\nMeasured over the surface." % [degrees, range_text]


func _resume(instrument: bool) -> void:
	if is_visible_in_tree() and _selected >= 0:
		resume_requested.emit(_seats[_selected].scope, instrument)


func resolve(workshop: Workshop, scope: Dictionary) -> int:
	if workshop != _workshop or _selected < 0 or scope != _seats[_selected].scope:
		return -1
	return Roster.find(workshop.line, scope)


func _navigate(bay: String) -> void:
	_order.assign([$Vertical, $Horizontal])
	_order.append_array(_choices)
	if _selected >= 0:
		_order.append_array([$Resume, $Bearing])
	_order.append_array([$Back, $Site])
	Fields.focus_order(_order)
	$Site.focus_neighbor_right = $Site.get_path_to($Back)
	$Back.focus_neighbor_left = $Back.get_path_to($Site)
	$Horizontal.focus_neighbor_left = $Horizontal.get_path_to($Vertical)
	$Vertical.focus_neighbor_right = $Vertical.get_path_to($Horizontal)
	if _selected >= 0:
		$Resume.focus_neighbor_left = $Resume.get_path_to($Bearing)
		$Bearing.focus_neighbor_right = $Bearing.get_path_to($Resume)
		$Resume.grab_focus()
	elif bay == "vertical":
		$Vertical.grab_focus()
	else:
		$Horizontal.grab_focus()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_pressed() or event.is_echo():
		return
	var focus := get_viewport().gui_get_focus_owner()
	if event is InputEventKey and event.keycode == KEY_TAB:
		Fields.cycle(_order, focus, event.shift_pressed)
	elif event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B):
		return_requested.emit()
	elif event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A \
			and not event.is_action_pressed("ui_accept") and focus in _order and focus is Button and not focus.disabled:
		# Raw A opens the chooser on press. It cannot confirm Roll out too.
		if focus == $Site:
			$"../FlightView".pad_confirmed.emit(event.device)
		focus.pressed.emit()
	else:
		return
	get_viewport().set_input_as_handled()

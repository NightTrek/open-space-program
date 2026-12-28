extends Node
## A delayed window can deliver several non-echo presses during one hold.
## Only a release, even in the same frame, makes the next tap deliberate.
var _down := {}


func _ready() -> void:
	var flight := get_node_or_null("../FlightView")
	if flight:
		flight.guide_took_key.connect(func(code: Key): _down[code] = true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_down.clear()
	elif what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and not _watch_menus():
		_down.clear()


func _watch_menus() -> bool:
	# An embedded popup can take focus and receive key-up in our window.
	# A submenu takes focus from the first menu instead of the root.
	if not is_inside_tree():
		return false
	# The popup can itself lose focus to another application before
	# the application-wide notification arrives.
	if not get_window().has_focus():
		_down.clear()
		return false
	var inside := false
	for menu in get_viewport().get_embedded_subwindows():
		if menu is PopupMenu:
			inside = true
			if not menu.window_input.is_connected(_repeat):
				menu.window_input.connect(_repeat)
				menu.focus_exited.connect(_watch_menus)
	return inside


func _input(event: InputEvent) -> void:
	if _repeat(event):
		get_viewport().set_input_as_handled()


func _repeat(event: InputEvent) -> bool:
	if not event is InputEventKey:
		return false
	var code: Key = event.keycode
	if not event.pressed:
		_down.erase(code)
		return false
	if event.echo:
		return false
	var host = get_parent()
	# Guide consumes only the steering keys that were active when it
	# took over. Keep their releases, field input and Ctrl+S available.
	if code not in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		if code == KEY_S and event.is_command_or_control_pressed():
			return false
		return _down.has(code) and host.page == "Range" \
			and not get_viewport().gui_get_focus_owner() is LineEdit
	var pilot: bool = host.page == "Range" or host._choosing()
	if not _down.has(code):
		_down[code] = pilot
		return false
	# Keep typing spaces in fields. Only guard gestures that start or
	# continue in the cockpit or launch chooser. Popups only report edges.
	if code == KEY_SPACE and get_viewport().gui_get_focus_owner() is LineEdit:
		return false
	return pilot or _down[code]

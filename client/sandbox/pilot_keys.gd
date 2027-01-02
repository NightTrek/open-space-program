extends Node
## A delayed window can deliver several non-echo presses during one hold.
## Only a release, even in the same frame, makes the next tap deliberate.
const ACCEPT_KEYS := [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]
const SAVE := KEY_MASK_CMD_OR_CTRL | KEY_S
var _down := {}


func _ready() -> void:
	# Only a shortcut accepted by Navigation starts a Save hold.
	get_parent().nav.save_shortcut.connect(func(): _down[SAVE] = true)
	var flight := get_node_or_null("../FlightView")
	if flight:
		flight.guide_took_key.connect(func(code: Key): _down[code] = true)
		flight.pad_confirmed.connect(func(device: int): _down[Vector2i(device, JOY_BUTTON_A)] = true)
		Input.joy_connection_changed.connect(_pad_connection)
		get_window().window_input.connect(_guard_schedule)


func _pad_connection(device: int, connected: bool) -> void:
	if not connected:
		_down.erase(Vector2i(device, JOY_BUTTON_A))


func _schedule() -> OptionButton:
	var planner = get_node_or_null("../Range/Planner")
	return planner.ui.nodes if planner and planner.ui.nodes.is_visible_in_tree() else null


func _guard_schedule(event: InputEvent) -> void:
	var held := false
	if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A:
		held = _down.has(Vector2i(event.device, JOY_BUTTON_A))
	elif event is InputEventKey and event.keycode in ACCEPT_KEYS:
		held = _down.has(event.keycode)
	# PopupMenu accepts a keyboard echo as well as another down.
	if not held or not event.is_action_pressed("ui_accept", true):
		return
	var schedule := _schedule()
	if not schedule:
		return
	var menu := schedule.get_popup()
	if not menu.visible or not menu.is_embedded() or not menu.has_focus():
		return
	var row := menu.get_focused_item()
	if row < 0 or row >= menu.item_count or menu.is_item_disabled(row):
		return
	# An embedded menu accepts the highlighted burn before scene _input.
	# Leave it no target for this press, then restore the highlight during
	# the same delivery so the next key can move or accept it immediately.
	var count := menu.item_count
	var caption := menu.get_item_text(row)
	var restore := func(delivered: InputEvent):
		if is_same(delivered, event) and menu.visible and menu.has_focus() and menu.get_focused_item() == -1 \
				and menu.item_count == count and not menu.is_item_disabled(row) and menu.get_item_text(row) == caption:
			menu.set_focused_item(row)
	menu.window_input.connect(restore, CONNECT_ONE_SHOT)
	menu.set_focused_item(-1)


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
	elif event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A \
			and event.is_action_pressed("ui_accept") and _native_confirm_focused():
		# F1 or Escape can cancel a native button before A comes up.
		# Let the button receive both edges, but keep repeats with its pad.
		_down[Vector2i(event.device, JOY_BUTTON_A)] = true


func _native_confirm_focused() -> bool:
	var button := get_viewport().gui_get_focus_owner() as Button
	if not button or button.disabled or not button.is_visible_in_tree():
		return false
	var host = get_parent()
	if host.page == "Centre" and not host._choosing():
		var centre := get_node_or_null("../Centre")
		return centre != null and centre.is_ancestor_of(button)
	if host.page != "Range":
		return false
	var deck = get_node_or_null("../Range")
	if not deck:
		return false
	# A report or instrument may close before a native button sees A-up.
	# Free flight handles A on press and signals pad_confirmed itself.
	var panel: Node = deck.pages.current
	if not panel:
		panel = deck.get_node_or_null("Report")
	return panel != null and panel.is_ancestor_of(button)


func _repeat(event: InputEvent) -> bool:
	# Only an accepted button press starts a hold. Track its release even
	# if focus has moved to a different button, page or embedded menu.
	if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A:
		var source := Vector2i(event.device, JOY_BUTTON_A)
		if not event.pressed:
			_down.erase(source)
			return false
		if _down.has(source):
			return true
		# The picker itself opens on mapped A-down. Let that event reach
		# the button, then keep repeats away from the highlighted burn.
		if event.is_action_pressed("ui_accept"):
			var schedule := _schedule()
			if schedule and schedule.has_focus() and not schedule.disabled and not schedule.get_popup().visible:
				_down[source] = true
		return false
	if not event is InputEventKey:
		return false
	var code: Key = event.keycode
	if not event.pressed:
		_down.erase(code)
		if code == KEY_S:
			_down.erase(SAVE)
		return false
	if event.echo:
		return false
	var host = get_parent()
	# Guide consumes only the steering keys that were active when it
	# took over. Keep their releases, field input and Ctrl+S available.
	if code not in ACCEPT_KEYS:
		if code == KEY_S and event.is_command_or_control_pressed():
			return _down.has(SAVE)
		# Releasing the modifier first cannot turn the same S into steering.
		var held := _down.has(code) or (code == KEY_S and _down.has(SAVE))
		return held and host.page == "Range" \
			and not get_viewport().gui_get_focus_owner() is LineEdit
	var pilot: bool = host.page == "Range" or host._choosing()
	if not _down.has(code):
		_down[code] = pilot
		return false
	# A second accept on Save all would replace the previous backup.
	# Leave other workshop buttons and text entry alone.
	var focus := get_viewport().gui_get_focus_owner()
	if focus == host.nav.get_node("Save") and event.is_action("ui_accept"):
		return true
	if code == KEY_SPACE and focus is LineEdit:
		return false
	return pilot or _down[code]

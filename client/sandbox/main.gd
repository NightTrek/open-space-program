extends Control
## Free assembly and physical flights. No program, freight or career state is
## instantiated here. The workshop uses its existing independent save slot.
const Workshop = preload("res://core/flightline/workshop.gd")
const Checkpoint = preload("res://client/flightline/checkpoint.gd")
const Bay = preload("res://client/sandbox/bay.gd")
const Deck = preload("res://client/flightline/deck.gd")
const PilotKeys = preload("res://client/sandbox/pilot_keys.gd")
const Navigation = preload("res://client/sandbox/navigation.gd")
const UI = preload("res://client/program/palette.gd")

var session := Workshop.new()
var slot := "user://program.json"
var panels := {}
var page := ""
var nav := Navigation.new()
var _previous := "Workshop"
var _return_focus: Control
var _chooser


func _ready() -> void:
	get_window().title = "Open Orbit  •  Sandbox"
	var backdrop := ColorRect.new()
	backdrop.color = UI.DARK
	backdrop.size = Vector2(1280, 800)
	add_child(backdrop)
	nav.name = "Nav"
	nav.action.connect(_action)
	add_child(nav)
	var bay := Bay.new()
	bay.message.connect(nav.notify)
	bay.site_requested.connect(_select_site)
	bay.pad_requested.connect(_place_pad)
	bay.rollout.connect(_launch)
	bay.resume_range.connect(show_page.bind("Range"))
	bay.backup.connect(read_save.bind(true))
	_mount("Workshop", bay)
	bay.sheet_changed.connect(_overlay_focus)
	show_page("Workshop")
	if get_tree().current_scene == self:
		# Observe presses before the pilot, navigation or launch chooser can
		# consume the event. Ordinary panels can change order during a hold.
		add_child(PilotKeys.new(), false, INTERNAL_MODE_BACK)
	if "--self-test" in OS.get_cmdline_user_args():
		preload("res://client/sandbox/checkride.gd").run(self)


func _mount(id: String, panel: Control) -> void:
	panel.name = id
	panel.size = Vector2(1280, 800)
	panel.hide()
	panels[id] = panel
	add_child(panel)
	move_child(nav, -1)


func _launch(design: Dictionary) -> void:
	if design != session.library.bench.snapshot():
		nav.notify("The assembly changed. Check the current design.")
	elif session.rollout():
		_show_rollout()
	else:
		nav.notify(session.reason)


func _show_rollout() -> void:
	# Leave either exterior camera in place. Pilot belongs to the previous craft.
	if panels.has("Range") and panels.Range.sky.camera_name() == "Pilot":
		panels.Range.sky.cycle_camera()
	show_page("Range")
	# Every rollout starts with a clear view of its pad or runway.
	if panels.Range.chart.visible:
		panels.Range._map()


func _choosing() -> bool:
	return _chooser != null and _chooser.visible


func _choose_launch() -> void:
	if page != "Centre" or _choosing():
		return
	if not _chooser:
		_chooser = load("res://client/sandbox/centre/launch_chooser.gd").new()
		_chooser.name = "LaunchChooser"
		_chooser.hide()
		_chooser.cancelled.connect(_cancel_launch)
		_chooser.rollout_requested.connect(_rollout)
		add_child(_chooser)
	# Cover the global strip as well as the centre. A newly mounted range
	# can have moved the strip back to the front since the previous visit.
	move_child(_chooser, -1)
	# A cancelled launch can return to the open editor. A successful
	# rollout uses the applied point and the next bay visit starts fresh.
	var popup = panels.Workshop.popup
	var editing_pad: bool = _previous == "Workshop" and popup.visible and popup.mode == "Pad"
	_chooser.present(session, editing_pad)
	_overlay_focus()


func _cancel_launch() -> void:
	if _choosing():
		_chooser.dismiss()
		_overlay_focus()
		panels.Centre.get_node("Site").grab_focus()


func _rollout(selection: RefCounted) -> void:
	if page != "Centre" or not _choosing():
		return
	var design: Dictionary = _chooser.resolve(session, selection)
	if design.is_empty():
		return
	if session.line.launch(design):
		_show_rollout()
	else:
		_chooser.reject(session.line.reason)


func _select_site(key: Dictionary) -> void:
	if not session.select_site(key):
		nav.notify(session.reason)
	panels.Workshop.set_sites(session.sites(), session.launch_site())


func _place_pad(key: Dictionary, pad: Dictionary) -> void:
	if not session.place_pad(key, pad):
		nav.notify(session.reason)
	else:
		nav.notify("Launch point set on %s." % session.launch_site().label)
	panels.Workshop.set_sites(session.sites(), session.launch_site())


func _cancel_hardware_drag() -> void:
	# A part dragged from either catalogue must not drop after the builder hides.
	var viewport := get_viewport()
	if page == "Workshop" and viewport.gui_is_dragging():
		var data: Variant = viewport.gui_get_drag_data()
		if data is Dictionary and data.get("source") == "hardware":
			viewport.gui_cancel_drag()


func _centre(focus: Control) -> void:
	if page == "Centre":
		_back()
		return
	_cancel_hardware_drag()
	_previous = page
	_return_focus = focus if focus and panels.Workshop.is_ancestor_of(focus) else null
	if not panels.has("Centre"):
		var centre = load("res://client/sandbox/centre/page.gd").new()
		centre.return_requested.connect(_back)
		centre.bay_requested.connect(_enter_bay)
		centre.resume_requested.connect(_resume)
		centre.launch_requested.connect(_choose_launch)
		_mount("Centre", centre)
	# Hiding the deck pauses time and settles any held controls before
	# collecting the fleet. Hiding the bay keeps its edit history alive.
	panels[page].hide()
	page = "Centre"
	panels.Centre.show()
	panels.Centre.present(session)
	_update_bar()


func _back() -> void:
	if page != "Centre":
		return
	if _choosing():
		_cancel_launch()
		return
	if _previous == "Workshop" and panels.Workshop.library == session.library:
		# Browsing and returning to the same bench preserves search and zoom.
		panels.Centre.hide()
		page = "Workshop"
		panels.Workshop.show()
		if is_instance_valid(_return_focus) and _return_focus.is_visible_in_tree():
			_return_focus.grab_focus()
		_return_focus = null
		_update_bar()
	else:
		show_page("Range" if session.line.active() else "Workshop")


func _enter_bay(kind: String) -> void:
	if page != "Centre" or _choosing():
		return
	if not session.library.visit_bay(kind):
		nav.notify(session.library.reason)
		return
	show_page("Workshop")


func _resume(scope: Dictionary, instrument: bool) -> void:
	if page != "Centre" or _choosing():
		return
	var index: int = panels.Centre.resolve(session, scope)
	if index < 0 or not session.line.select(index, scope.piece):
		panels.Centre.present(session)
		nav.notify("The fleet changed. Choose a vehicle again.")
		return
	show_page("Range")
	if instrument:
		panels.Range.open_survey()


func show_page(id: String) -> void:
	if id == "Range":
		if not session.line.active():
			nav.notify("Roll out a design to begin a flight.")
			return
		_cancel_hardware_drag()
		if not panels.has(id):
			var deck := Deck.new()
			deck.survey_pilot = true
			deck.navigate.connect(show_page)
			deck.message.connect(nav.notify)
			_mount(id, deck)
	elif id != "Workshop":
		return
	_cancel_launch()
	_return_focus = null
	page = id
	for key in panels:
		panels[key].visible = key == page
	if page == "Workshop":
		panels.Workshop.set_sites(session.sites(), session.launch_site())
		panels.Workshop.present(session.library)
	else:
		panels.Range.present(session)
	_update_bar()


func _update_bar() -> void:
	nav.present(page, session.library.bench.bay, session.line)


func _overlay_focus() -> void:
	# The open sheet opts back into focus. Keep both the header and the
	# obscured bench out of keyboard navigation without blocking clicks.
	var modal := panels.Workshop.active_sheet != null or _choosing()
	focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED if modal else FOCUS_BEHAVIOR_INHERITED


func _process(_delta: float) -> void:
	_update_bar()


func write_save() -> void:
	var held: Array = panels.Range.held_axes(session) if panels.has("Range") else []
	if Checkpoint.write(slot + ".workshop", session, held):
		nav.notify("Workshop saved")
	else:
		nav.notify("Save failed. Previous file kept.")


func read_save(backup := false) -> void:
	# Validate off to the side. Release held flight controls on the old
	# session only, so they cannot issue input to a newly loaded aircraft.
	var candidate := Workshop.new()
	var path := slot + ".workshop" + (".bak" if backup else "")
	if not Checkpoint.read(path, candidate):
		nav.notify("No valid backup. Unchanged." if backup else "No valid save. Try Load backup.")
		return
	# A restore can replace the bench without leaving Assembly.
	_cancel_hardware_drag()
	if panels.has("Range"):
		panels.Range.pause()
	session = candidate
	show_page("Range" if session.line.active() else "Workshop")
	nav.notify("Backup restored" if backup else "Workshop restored")


func _action(id: String) -> void:
	if _choosing():
		if id == "Centre":
			_cancel_launch()
		return
	# Title edits commit on focus release, including a keyboard save.
	# An open dialog owns its draft until the player applies it.
	var focus := get_viewport().gui_get_focus_owner()
	var sheet: Control = panels.Workshop.active_sheet
	if focus is LineEdit and not (sheet and sheet.is_ancestor_of(focus)):
		focus.release_focus()
	match id:
		"Centre": _centre(focus)
		"Workshop", "Range":
			if page != id:
				show_page(id)
		"New":
			if page == "Workshop":
				var previous := session.library.bench
				panels.Workshop.new_design()
				if session.library.bench != previous:
					_cancel_hardware_drag()
		"Rotate":
			if page == "Workshop":
				panels.Workshop.rotate_copy()
		"Save": write_save()
		"Restore": read_save()
		"Backup": read_save(true)
	_update_bar()

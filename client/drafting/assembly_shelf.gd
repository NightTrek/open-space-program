extends "res://client/drafting/assembly_layout.gd"
## A detached branch can be inspected without changing the working design.
## The host owns the placement preview and the decision to attach it.
const Cards = preload("res://client/drafting/assembly_cards.gd")
const Preview = preload("res://client/drafting/assembly_preview.gd")
const Library = preload("res://core/drafting/library.gd")
signal placement_requested(id: int)
signal changed
var selected_id := 0
var preview: Preview
var _library: Library
var _selection := {}
var _entries := []
var _filtered_text := ""
var _active := {}
var _reviewed := {}
var _member := 0
var _socket := {}
var _ports := false
var _spread := false


func _ready() -> void:
	super()
	# Hiding the workshop drops the mouse grab with an internal release.
	# Cancel a held press before the hidden button can confirm removal.
	visibility_changed.connect(func(): $Confirm.disabled = not is_visible_in_tree())
	action.connect(_action)
	collection.describe_pages("saved assemblies")
	collection.picked.connect(_pick_entry)
	members.picked.connect(_pick_member)
	$Search.text_changed.connect(_search)
	$Search.text_submitted.connect(func(_value): _focus_entry())
	$Name.text_submitted.connect(func(_value): _save())


func present(source: Library, preferred := 0) -> void:
	if not is_node_ready():
		await ready
	_library = source
	_selection = source.assembly_preview()
	_close_review()
	_spread = false
	_label($Design, source.bench.title)
	$Name.text = _selection.get("name", "")
	$Root.text = "#%d" % _selection.root if _selection else ""
	$Search.clear()
	show()
	_reload(preferred)
	if _active and not selected_id:
		$Name.grab_focus()
		$Name.select_all()
	else:
		_focus_entry()


func _label(control: Label, text: String) -> void:
	control.text = text.replace("\n", " ").replace("\r", " ")
	control.tooltip_text = text
	control.accessibility_name = text
	# The shared label style ignores pointer events. Make truncated captions
	# hoverable without taking keyboard focus away from the editor.
	var font := control.get_theme_font("font")
	var points := control.get_theme_font_size("font_size")
	var width := font.get_string_size(control.text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	control.mouse_filter = MOUSE_FILTER_PASS if width > control.size.x else MOUSE_FILTER_IGNORE


func _message(text: String, tint := UI.SUB) -> void:
	_label($Status, text)
	$Status.add_theme_color_override("font_color", tint)


func _reload(preferred := 0) -> void:
	_entries = _library.assembly_index()
	_entries.reverse()
	for row in _entries:
		row.terms = Cards.terms(row)
	_filter(preferred)


func _search(value: String) -> void:
	# A removal can reload the edited search before text_changed arrives.
	# Applying it twice would replace the receipt with a preview hint.
	if value != _filtered_text:
		_filter(selected_id if value.strip_edges().is_empty() else -1)


func _filter(preferred: int) -> void:
	_filtered_text = $Search.text
	var query := _filtered_text.strip_edges().to_lower()
	var words := Array(query.split(" ", false))
	var rows := _entries if query.is_empty() else _entries.filter(
		func(row): return words.all(func(word): return word in row.terms))
	var at := rows.find_custom(func(row): return row.id == preferred)
	if at < 0 and rows and (not _selection or preferred != 0 or query):
		at = 0
	var empty := "Save a branch to use those parts in another design." if not query else "No assemblies match your search."
	collection.present(rows, at, empty, Cards.entry)
	$Count.text = "%d saved" % _entries.size() if not query else "%d of %d" % [rows.size(), _entries.size()]
	if at >= 0:
		_pick_entry(at)
	else:
		_open(_selection if not query else {})


func _pick_entry(index: int) -> void:
	var row: Dictionary = collection.rows[index]
	var item := _library.assembly(row.id)
	_open(item)
	if not item:
		_message("That assembly is no longer available.", UI.SUN)


func _open(item: Dictionary) -> void:
	_active = item
	selected_id = item.get("id", 0)
	_member = item.get("root", 0)
	_socket = {}
	var saving := not selected_id and not item.is_empty()
	branch.present(Cards.entry(_selection), saving)
	branch.disabled = _selection.is_empty()
	_editor_mode(saving)
	_label($AssemblyTitle, item.get("name", "Preview"))
	$Bay.text = Cards.bay(item.bay) if item else ""
	$NoPreview.visible = item.is_empty()
	$Gesture.visible = not item.is_empty()
	$NoPreview.text = "Choose a saved assembly or select a part in the bay."
	for tool in [$Fit, $Focus, $Explode, $Parts, $Ports]:
		tool.disabled = item.is_empty()
	if item:
		var fuel := 0.0
		for row in item.parts:
			fuel += Cards.profile(row).fuel_kg * row.fill
		$Size.text = str(item.count)
		$Mass.text = Cards.Row.kg(item.mass_kg)
		$Fuel.text = Cards.Row.kg(fuel)
		$Open.text = str(item.ports.size())
		if not preview:
			preview = Preview.new()
			preview.name = "Preview"
			preview.position = VIEW.position
			preview.size = VIEW.size
			preview.selected_part.connect(_picked_mesh)
			add_child(preview)
			move_child(preview, $Shade.get_index())
			_preview_focus()
		preview.show()
	else:
		for value in [$Size, $Mass, $Fuel, $Open]:
			value.text = "—"
		if preview:
			preview.hide()
	_show_members(false)
	if item:
		preview.frame_all()


func _preview_focus() -> void:
	var ring := Panel.new()
	ring.name = "FocusRing"
	ring.mouse_filter = MOUSE_FILTER_IGNORE
	ring.add_theme_stylebox_override("panel", UI.focus_ring())
	ring.hide()
	preview.add_child(ring)
	ring.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	preview.accessibility_description = "Use the arrow keys to pan and Home to fit the assembly."
	var pointer: String = $Gesture.text
	preview.focus_entered.connect(func():
		ring.show()
		$Gesture.text = "Arrows to pan   ·   Home to fit")
	preview.focus_exited.connect(func():
		ring.hide()
		$Gesture.text = pointer)


func _editor_mode(saving: bool) -> void:
	for field in [$Caption, $Name, $Capture]:
		field.visible = saving
	for field in [$Host, $Mate, $Place, $Remove]:
		field.visible = selected_id > 0
	$Hint.visible = selected_id > 0
	if not _active:
		$Purpose.text = "No selection"
		_message("Choose a branch or search the collection.")
	elif saving:
		$Purpose.text = "New assembly"
		_message("Copies the selected part and all its attachments.")
	else:
		$Purpose.text = "Placement"
		var host := _library.bench.item(_library.bench.selected)
		_label($Host, "Host   " + Cards.host_name(host) if host else "Host   Empty design")
		var mate: String = _active.mate.capitalize() if _active.mate else "Automatic"
		_label($Mate, "Mate   %s   ·   %s" % [mate, Cards.profile(_active).name] if host else "This assembly becomes the root.")
		$Hint.text = "Check the fit before attaching." if host else "Preview the assembly in the bay."
		_message("Inspect the parts or choose an open port to locate it in 3D.")


func _show_members(ports: bool) -> void:
	_ports = ports
	Look.mark($Parts, not ports and not _active.is_empty())
	Look.mark($Ports, ports and not _active.is_empty())
	members.describe_pages("open ports" if ports else "parts")
	var rows: Array = _active.get("ports" if ports else "parts", [])
	var at := rows.find_custom(func(row): return (row.member if ports else row.id) == _member)
	var empty := "No open ports on this branch." if ports else "Choose an assembly to inspect its parts."
	members.present(rows, maxi(0, at) if rows else -1, empty, Cards.port if ports else Cards.member)
	if rows:
		_pick_member(members.index)
	else:
		_socket = {}
		_label($Detail, "")
		_draw_part()


func _pick_member(index: int) -> void:
	var target: Dictionary = members.rows[index]
	_socket = target if _ports else {}
	_member = target.member if _ports else target.id
	_label($Detail, Cards.port_detail(target) if _ports else Cards.member_detail(target))
	_draw_part()


func _picked_mesh(id: int) -> void:
	_member = id
	_show_members(false)


func _draw_part() -> void:
	Look.mark($Explode, _spread and not _active.is_empty())
	if _active:
		preview.show_part(_active, _member, _socket, _spread)


func _same_selection() -> bool:
	if _library.assembly_preview() == _selection:
		return true
	var placing := selected_id > 0
	present(_library, selected_id)
	if placing:
		_message("The host changed. Check the current host before placing this assembly.", UI.SUN)
	else:
		_message("The selection changed. Review the current branch before saving.", UI.SUN)
	return false


func _save() -> void:
	if not _selection or not $Capture.visible or $Shade.visible or not _same_selection():
		return
	var id := _library.capture_assembly($Name.text, _selection.root)
	if not id:
		_message(_library.reason, UI.SUN)
		return
	$Search.clear()
	_reload(id)
	_message("Assembly #%d in collection. The top bar saves to disk." % id)
	$Place.grab_focus()
	changed.emit()


func _close_review() -> void:
	_reviewed = {}
	_reviewing(false)


func _current(entry: Dictionary) -> Dictionary:
	var saved := _library.assembly(entry.get("id", 0))
	if saved and saved == entry:
		return saved
	_close_review()
	_reload()
	_focus_entry()
	_message("The collection changed. Select an assembly again.", UI.SUN)
	return {}


func _remove() -> void:
	if not $Shade.is_visible_in_tree() or not _current(_reviewed):
		return
	var id: int = _reviewed.id
	_close_review()
	if not _library.remove_assembly(id):
		_message(_library.reason, UI.SUN)
		$Remove.grab_focus()
		return
	_reload(-1)
	_focus_entry()
	_message("Assembly #%d removed from the collection." % id)
	changed.emit()


func _focus_entry() -> void:
	if collection.current() and collection.index >= 0:
		collection.current().grab_focus()
	elif _active:
		branch.grab_focus()
	else:
		$Search.grab_focus()


func _action(id: String) -> void:
	match id:
		"Back": hide()
		"Branch":
			$Search.clear()
			_filter(0)
			$Name.grab_focus()
			$Name.select_all()
		"Parts", "Ports":
			# Several sockets can share a part. Rebuilding the active tab
			# would jump to the first open socket on that part.
			if _ports != (id == "Ports"):
				_show_members(id == "Ports")
		"Fit": preview.frame_all()
		"Focus": preview.focus_part(_member)
		"Explode":
			_spread = not _spread
			_draw_part()
		"Capture": _save()
		"Place":
			if _current(_active) and _same_selection():
				var placed := selected_id
				hide()
				placement_requested.emit(placed)
		"Remove":
			# A deferred search can change the selection while the dialog is open.
			# Keep the library's detached copy of the branch named in the question.
			_reviewed = _current(_active)
			if _reviewed:
				var entry := "#%d   %s" % [_reviewed.id, _reviewed.name]
				_label($ReviewName, entry)
				$Cancel.accessibility_description = "Keep %s in the collection." % entry
				$Confirm.accessibility_description = "Remove %s from the collection only." % entry
				_reviewing(true)
				$Cancel.grab_focus()
		"Cancel":
			_close_review()
			_search($Search.text)
			if $Remove.is_visible_in_tree():
				$Remove.grab_focus()
			else:
				$Search.grab_focus()
		"Confirm": _remove()


func _cycle(owner: Control, delta: int) -> void:
	var controls := [$Cancel, $Confirm] if $Shade.visible else [
		$Back, branch, $Search, collection.current(), $Collection/Previous, $Collection/Next,
		preview, $Fit, $Focus, $Explode, $Parts, $Ports, members.current(), $Members/Previous, $Members/Next,
		$Name, $Capture, $Place, $Remove]
	var stops := controls.filter(func(node): return node and node.is_visible_in_tree() and not (
		node is BaseButton and node.disabled))
	var at := stops.find(owner)
	stops[posmod(at+delta, stops.size()) if at >= 0 else 0].grab_focus()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey or not event.pressed:
		return
	var owner_node := get_viewport().gui_get_focus_owner()
	var key: Key = event.keycode
	if key == KEY_ESCAPE:
		if not event.echo:
			_action("Cancel" if $Shade.visible else "Back")
	elif key == KEY_TAB:
		_cycle(owner_node, -1 if event.shift_pressed else 1)
	elif $Shade.visible:
		if key in [KEY_LEFT, KEY_UP, KEY_RIGHT, KEY_DOWN]:
			_cycle(owner_node, 1)
		else:
			return
	elif (event.ctrl_pressed or event.meta_pressed) and key == KEY_F:
		$Search.grab_focus()
		$Search.select_all()
	elif owner_node == $Search and key in [KEY_UP, KEY_DOWN, KEY_PAGEUP, KEY_PAGEDOWN]:
		collection.navigate(key, false)
	elif owner_node is LineEdit:
		return
	elif owner_node and collection.is_ancestor_of(owner_node) and collection.navigate(key):
		pass
	elif owner_node and members.is_ancestor_of(owner_node) and members.navigate(key):
		pass
	elif key in [KEY_LEFT, KEY_UP, KEY_RIGHT, KEY_DOWN] and owner_node != preview:
		_cycle(owner_node, -1 if key in [KEY_UP, KEY_LEFT] else 1)
	elif key == KEY_F and preview and preview.visible:
		preview.frame_all()
	else:
		return
	get_viewport().set_input_as_handled()

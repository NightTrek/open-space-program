extends "res://tests/docking_day.gd"
## The cards can show the same vehicle. Check the side and destination of
## each real control, including the preview's collars and the range it reads.
const TITLE := "Vela orbital survey vehicle carrying the long range recorder"
const KITS := ["Kit   /   Plover", "Kit   /   Beacon House", "Bench   /   " + TITLE, "Copy 01   /   " + TITLE]
const FLIGHTS := ["Flight 01   /   " + TITLE, "Flight 02   /   Plover", "Flight 03   /   Beacon House"]
const ROLES := ["Chaser", "Target"]
var form
var before: Dictionary
var checkpoint: String


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("names." + id, actual, expected)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://pairing-names.json"
	root.add_child(app)
	await process_frame
	await text_in("Workshop/Title", TITLE)
	await click("Workshop/Fly")
	line = app.session.line
	deck = app.panels.Range
	await click("Nav/Save")
	checkpoint = FileAccess.get_sha256(app.slot + ".workshop")
	check("checkpoint", checkpoint.is_empty(), false)
	await _practice()
	await _existing()
	await _lone_receiver()
	print("DONE ", count)
	quit(1 if failed else 0)


func _unchanged(tag: String) -> void:
	var clean := FileAccess.get_sha256(app.slot + ".workshop") == checkpoint
	for suffix in ["", ".workshop.bak", ".workshop.tmp", ".workshop.bak.tmp"]:
		clean = clean and not FileAccess.file_exists(app.slot + suffix)
	check(tag + ".read_only", [before == app.session.snapshot(), clean, line.clock_s, deck.rate,
		deck.busy(), line.berthing() == null], [true, true, 0.0, 0.0, false, true])


func _names(tag: String) -> void:
	var actual := []
	for role in ROLES:
		for suffix in ["", "Prev", "Next", "PortPrev", "PortNext"]:
			actual.append(form.get_node(role + suffix).accessibility_name)
	check(tag + ".names", actual, [
		"Chaser vehicle", "Previous chaser vehicle", "Next chaser vehicle",
		"Previous chaser collar", "Next chaser collar",
		"Target vehicle", "Previous target vehicle", "Next target vehicle",
		"Previous target collar", "Next target collar"])


func _face(id: int, dual: bool) -> Array:
	if id == 0:
		return ["No exposed collar"]
	if id == 6:
		return ["Haven 125", "#6", "bottom face", "2 of 2"]
	return ["Haven 125", "#2", "top face", "1 of 2" if dual else "Only exposed collar"]


func _check_card(side: int, labels: Array, row: int, id: int, errors: Array, unavailable: Array) -> void:
	var role: String = ROLES[side]
	var picker: OptionButton = form.get_node(role)
	var label: String = labels[row]
	var dual := label.ends_with("Beacon House")
	var face := _face(id, dual)
	if picker.selected != row or picker.text != label or picker.get_tooltip() != label:
		errors.append(role + ".selection")
	if picker.item_count != labels.size():
		errors.append(role + ".choices")
	else:
		for i in labels.size():
			if picker.get_item_text(i) != labels[i] or picker.get_item_tooltip(i) != labels[i]:
				errors.append(role + ".choice." + str(i))
	for term in [label] + face:
		if not picker.accessibility_description.contains(term):
			errors.append(role + ".value." + term)
	for step in [-1, 1]:
		var suffix := "Prev" if step < 0 else "Next"
		var next: String = labels[posmod(row + step, labels.size())]
		for kind in ["", "Port"]:
			var button: Button = form.get_node(role + kind + suffix)
			var enabled: bool = dual if kind else labels.size() > 1
			if button.disabled == enabled or button.focus_mode != Control.FOCUS_ALL:
				unavailable.append(button.name)
			var terms := [next if enabled else "Only one flight"]
			if kind:
				terms = _face(6 if id == 2 else 2, dual) if dual else face
			var tip := button.get_tooltip(button.size / 2.0)
			if not tip.contains(button.accessibility_name) or tip.is_empty():
				errors.append(str(button.name) + ".direction")
			for term in terms:
				if not tip.contains(term) or not button.accessibility_description.contains(term):
					errors.append(str(button.name) + "." + term)


func _audit(tag: String, labels: Array, rows: Array, ports: Array, valid: bool) -> void:
	var shown := []
	if form.preview:
		var view: Dictionary = form.preview.view()
		shown = [view.a.id, view.b.id]
	check(tag + ".selection", [form._sources.selected, form._sources.ports, shown],
		[rows, ports, ports if valid else []])
	check(tag + ".preview", [form.is_visible_in_tree(), form._eye.is_visible_in_tree(),
		form.get_node("Confirm").disabled, form.get_node("Plan").disabled], [true, valid, not valid, not valid])
	var errors := []
	var unavailable := []
	for side in 2:
		_check_card(side, labels, rows[side], ports[side], errors, unavailable)
	check(tag + ".availability", unavailable, [])
	check(tag + ".help", errors, [])
	_unchanged(tag)


func _keyboard(id: String) -> void:
	var button: Button = form.get_node(id)
	button.grab_focus()
	await press(KEY_ENTER)
	check("focus." + id, root.gui_get_focus_owner() == button, true)


func _pick(role: String, index: int) -> void:
	var picker: OptionButton = form.get_node(role)
	await click(FORM + role)
	var menu := picker.get_popup()
	check(role + ".open", menu.visible, true)
	for i in menu.item_count:
		if menu.get_focused_item() == index:
			break
		await press(KEY_DOWN)
	await press(KEY_ENTER)
	check(role + ".picked", [menu.visible, picker.selected], [false, index])


func _practice() -> void:
	before = app.session.snapshot().duplicate(true)
	await click("Range/Flights")
	await click("Range/Report/Rehearse")
	form = app.get_node(FORM)
	_names("practice")
	_audit("start", KITS, [0, 1], [2, 2], true)
	await capture("pairing_names_practice")
	_tap(FORM + "ChaserPortNext")
	_tap(FORM + "ChaserPrev")
	_audit("copy", KITS, [3, 1], [0, 2], false)
	await _keyboard("ChaserNext")
	_tap(FORM + "TargetNext")
	_audit("bench", KITS, [0, 2], [2, 0], false)
	await _keyboard("TargetPrev")
	_tap(FORM + "ChaserNext")
	_tap(FORM + "TargetPortNext")
	_audit("twins", KITS, [1, 1], [2, 6], true)
	await _keyboard("ChaserPortPrev")
	_audit("both_rear", KITS, [1, 1], [6, 6], true)
	_tap(FORM + "ChaserPortNext")
	await _keyboard("TargetPortPrev")
	_audit("both_front", KITS, [1, 1], [2, 2], true)
	await _pick("Chaser", 0)
	_audit("kit", KITS, [0, 1], [2, 2], true)
	_tap(FORM + "Existing")
	_names("single")
	_audit("single", [FLIGHTS[0]], [0, 0], [0, 0], false)
	var box: OptionButton = form.get_node("Chaser")
	var width := box.get_theme_font("font").get_string_size(box.text, HORIZONTAL_ALIGNMENT_LEFT,
		-1, box.get_theme_font_size("font_size")).x
	check("clipped", box.clip_text and width > box.size.x, true)
	await capture("pairing_names_single")
	_tap(FORM + "Confirm")
	_unchanged("blocked")
	_tap(FORM + "Practice")
	_audit("reset", KITS, [0, 1], [2, 2], true)
	await click(FORM + "Confirm")
	check("created", [line.berth_ids(), line.clock_s, line.flights.size()], [[2, 3], 0.0, 3])
	await click(PILOT + "Return")
	await click("Range/Flights")
	await click("Range/Report/End")


func _existing() -> void:
	before = app.session.snapshot().duplicate(true)
	await click("Range/Flights")
	await click("Range/Report/Live")
	_names("live")
	_audit("live", FLIGHTS, [1, 2], [2, 2], true)
	await _keyboard("TargetPortNext")
	_audit("rear", FLIGHTS, [1, 2], [2, 6], true)
	await capture("pairing_names_live")
	await click(FORM + "Plan")
	check("approach", app.get_node(ROOT + "Approach").is_visible_in_tree(), true)
	await click(ROOT + "Approach/Back")
	_audit("resume", FLIGHTS, [1, 2], [2, 6], true)
	_tap(FORM + "ChaserNext")
	_audit("same", FLIGHTS, [2, 2], [2, 6], false)
	check("warning", form._placeholder.is_visible_in_tree() and
		form._placeholder.text.contains("Select two different launches"), true)
	_tap(FORM + "Confirm")
	await _pick("Target", 1)
	_audit("reverse", FLIGHTS, [2, 1], [2, 2], true)
	await press(KEY_ESCAPE)
	_unchanged("cancel")


func _lone_receiver() -> void:
	# Leave a single real two-collar vehicle. Changing a vehicle when there
	# is no alternative used to silently reset this side to the front collar.
	for i in 2:
		await click("Range/Flights")
		await click("Range/Report/Focus0")
		await click("Range/Flights")
		await click("Range/Report/Retire")
		await click("Range/Report/Retire")
	before = app.session.snapshot().duplicate(true)
	await click("Range/Flights")
	await click("Range/Report/Live")
	_tap(FORM + "ChaserPortPrev")
	_tap(FORM + "TargetPortNext")
	_audit("lone_rear", [FLIGHTS[2]], [0, 0], [6, 6], false)
	_tap(FORM + "ChaserPrev")
	_tap(FORM + "TargetNext")
	_audit("no_reset", [FLIGHTS[2]], [0, 0], [6, 6], false)
	await _keyboard("ChaserPrev")
	await _keyboard("TargetNext")
	_audit("key_no_reset", [FLIGHTS[2]], [0, 0], [6, 6], false)
	_tap(FORM + "ChaserPortNext")
	_tap(FORM + "TargetPortPrev")
	_audit("lone_front", [FLIGHTS[2]], [0, 0], [2, 2], false)

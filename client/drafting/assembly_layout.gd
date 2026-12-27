extends Control
## Geometry in the workshop's fixed content coordinates, below navigation.
const UI = preload("res://client/program/palette.gd")
const Look = preload("res://client/drafting/assembly_style.gd")
const Fields = preload("res://client/controls/inputs.gd")
const List = preload("res://client/drafting/assembly_list.gd")
const Entry = List.Entry
const VIEW := Rect2(336, 118, 595, 418)
signal action(id: String)
var _review := []
var collection := List.new()
var members := List.new()
var branch := Entry.new()


func _line(id: String, rect: Rect2, copy := "", points := 15, tint := UI.TEXT, right := false) -> Label:
	var label := UI.text(self, rect, copy, points, tint, right)
	label.name = id
	return label


func _button(id: String, rect: Rect2, copy: String, accent := false, points := 15) -> Button:
	return UI.button(self, id, rect, copy, action.emit.bind(id), accent, points)


func _field(rect: Rect2, tint: Color) -> void:
	var plane := ColorRect.new()
	plane.position = rect.position
	plane.size = rect.size
	plane.color = tint
	plane.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(plane)


func _background(id: String, tint: Color) -> void:
	var plane := ColorRect.new()
	plane.name = id
	plane.color = tint
	plane.size = size
	plane.mouse_filter = MOUSE_FILTER_STOP
	add_child(plane)


func _ready() -> void:
	size = Vector2(1280,720)
	clip_contents = true
	mouse_filter = MOUSE_FILTER_STOP
	_background("Background", UI.DARK)
	_field(Rect2(0, 60, 1280, 1), UI.EDGE)
	_button("Back", Rect2(25,15,126,36), "‹   Assembly")
	_line("Title", Rect2(171,13,157,39), "Assemblies", 21)
	_line("Design", Rect2(332,13,273,39), "", 16, UI.SUB)
	_line("Status", Rect2(610,13,639,39), "", 14, UI.SUB, true)
	_archive()
	_studio()
	_hardware()
	_editor()
	for tool in [$Back, $Fit, $Focus, $Explode, $Parts, $Ports]:
		Look.quiet(tool)
	_review_controls()
	hide()


func _archive() -> void:
	_field(Rect2(0, 61, 326, 659), UI.GLASS)
	_line("Selection", Rect2(28,78,221,28), "Current branch", 18)
	_line("Root", Rect2(241,80,71,26), "", 14, UI.SUB, true)
	branch.name = "Branch"
	branch.position = Vector2(28,113)
	branch.size = Vector2(284,50)
	branch.pressed.connect(action.emit.bind("Branch"))
	add_child(branch)
	_line("Saved", Rect2(28,174,151,29), "Collection", 18)
	_line("Count", Rect2(183,176,129,26), "", 14, UI.SUB, true)
	var search := Fields.field(self, "Search", Rect2(28,211,284,38), "Find a name, root or bay", "", 15)
	search.clear_button_enabled = true
	search.tooltip_text = "Search saved assemblies by name, ID, root part or bay   ·   Ctrl+F"
	search.accessibility_name = "Search saved assemblies"
	collection.name = "Collection"
	collection.position = Vector2(28,260)
	collection.size = Vector2(284,432)
	add_child(collection)


func _studio() -> void:
	_line("AssemblyTitle", Rect2(350,76,381,34), "", 19)
	_line("Bay", Rect2(731,78,184,30), "", 14, UI.SUB, true)
	var none := _line("NoPreview", Rect2(416,226,435,170), "", 19, UI.SUB)
	none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button("Fit", Rect2(349,547,79,37), "Fit")
	_button("Focus", Rect2(437,547,99,37), "Focus")
	_button("Explode", Rect2(545,547,116,37), "Explode")
	_line("Gesture", Rect2(665,548,249,35), "Drag to rotate   ·   Scroll to zoom", 14, UI.SUB, true)
	var fields := [["Size", "Parts"], ["Mass", "Loaded mass"], ["Fuel", "Propellant"], ["Open", "Open ports"]]
	for i in fields.size():
		var pair: Array = fields[i]
		var x := 352+145*i
		_line(pair[0]+"Label", Rect2(x,611,134,26), pair[1], 14, UI.SUB)
		_line(pair[0], Rect2(x,640,134,35), "", 20)


func _hardware() -> void:
	_field(Rect2(941, 61, 339, 659), UI.GLASS)
	_button("Parts", Rect2(955,82,141,37), "Parts")
	_button("Ports", Rect2(1104,82,148,37), "Open ports")
	members.name = "Members"
	members.position = Vector2(955,130)
	members.size = Vector2(297,315)
	add_child(members)
	_line("Detail", Rect2(955,452,297,35), "", 14, UI.SUB)


func _editor() -> void:
	_field(Rect2(955, 502, 297, 1), UI.EDGE)
	_line("Purpose", Rect2(955,519,297,28), "", 18)
	_line("Caption", Rect2(955,551,297,23), "Assembly name", 14, UI.SUB)
	var field := Fields.field(self, "Name", Rect2(955,578,297,38), "Use the root part name", "", 15)
	field.accessibility_name = "Assembly name"
	_line("Host", Rect2(955,551,297,25))
	_line("Mate", Rect2(955,578,297,25))
	_line("Hint", Rect2(955,607,297,41), "", 14, UI.SUB).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button("Capture", Rect2(955,650,297,42), "Save branch", true, 16)
	_button("Place", Rect2(955,650,176,42), "Place in bay   →", true, 16)
	UI.paint(_button("Remove", Rect2(1140,650,112,42), "Remove…"), Color("382932"), UI.RED)


func _review_controls() -> void:
	var start := get_child_count()
	_background("Shade", Color("020a14cd"))
	var card := UI.panel(self, Rect2(368,229,544,246), UI.PANEL)
	card.name = "Question"
	card.mouse_filter = MOUSE_FILTER_STOP
	_line("Review", Rect2(394,247,492,35), "Remove this assembly?", 22)
	_line("ReviewName", Rect2(394,288,492,31), "", 18)
	var note := "This removes the saved entry from the collection. Parts already attached to designs or in flight stay in place."
	_line("ReviewNote", Rect2(394,324,492,71), note, 15, UI.SUB).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button("Cancel", Rect2(394,410,238,43), "Keep assembly")
	UI.paint(_button("Confirm", Rect2(647,410,239,43), "Remove assembly"), UI.RED, UI.DARK)
	_review = get_children().slice(start)
	_reviewing(false)


func _reviewing(visible_now: bool) -> void:
	for node in _review:
		node.visible = visible_now

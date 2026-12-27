extends Control
## Show only the common placement controls. The inspector still owns
## validation, the proposed pattern, the batch review and the undo record.
const Keycap = preload("res://client/sandbox/assembly_floor/key.gd")
const Fields = preload("res://client/controls/inputs.gd")
var editor
var amount: LineEdit


func setup(inspector) -> void:
	editor = inspector
	name = "Pattern"
	position = Vector2(465, 743)
	size = Vector2(308, 44)
	mouse_filter = MOUSE_FILTER_IGNORE
	for label in ["Single", "Mirror", "Radial"]:
		var button := Keycap.new()
		var rect := Rect2(get_child_count() * 77, 0, 75, 44)
		button.setup(label, rect, label + " symmetry", "Placement   ·   " + label, Keycap.STEEL, label)
		button.toggle_mode = true
		button.pressed.connect(editor._pattern.bind(label))
		add_child(button)
	amount = Fields.field(self, "Count", Rect2(232, 0, 76, 44), "Count", "4", 16)
	amount.accessibility_name = "Radial copies"
	amount.tooltip_text = "Number of radial copies"
	amount.alignment = HORIZONTAL_ALIGNMENT_CENTER
	amount.text_changed.connect(_change_count)
	amount.text_submitted.connect(func(_copy): amount.release_focus())


func _change_count(value: String) -> void:
	editor.get_node("Count").text = value
	editor.preview()


func present() -> void:
	for label in ["Single", "Mirror", "Radial"]:
		var button: Button = get_node(label)
		button.disabled = editor.get_node(label).disabled
		button.set_pressed_no_signal(editor.symmetry == label.to_lower())
	var field: LineEdit = editor.get_node("Count")
	amount.visible = field.editable
	if field.text != amount.text:
		amount.text = field.text

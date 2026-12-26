extends Control
## A large placement can be abandoned before the bench changes. The hardware
## count stays in the design domain. This page decides how often to yield.
const UI = preload("res://client/program/palette.gd")
const Fields = preload("res://client/controls/inputs.gd")
const Placement = preload("res://core/drafting/placement.gd")
signal prepared(work: Placement)
var _job: Placement
var _title: Label
var _summary: Label
var _fill: ColorRect


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	position = Vector2(0, 76)
	size = Vector2(1280, 724)
	var shade := ColorRect.new()
	shade.size = size
	shade.color = Color("020c19ba")
	add_child(shade)
	UI.panel(self, Rect2(360, 232, 560, 224))
	_title = UI.text(self, Rect2(383, 251, 510, 34), "", 21)
	_summary = UI.text(self, Rect2(383, 295, 510, 54), "", 16, UI.SUB)
	_summary.name = "Summary"
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fill = ColorRect.new()
	_fill.position = Vector2(383, 363)
	_fill.color = UI.SEA
	add_child(_fill)
	UI.button(self, "Cancel", Rect2(383, 393, 136, 43), "Cancel", cancel)
	UI.button(self, "Build", Rect2(680, 393, 215, 43), "Build full pattern", _begin, true)
	visibility_changed.connect(_visibility)
	cancel()


func _visibility() -> void:
	if not is_visible_in_tree() and _job:
		cancel()


func present(work: Placement, shown := -1) -> void:
	_job = work
	_title.text = "Add %d parts?" % _job.count
	var note := "Review the proposed pattern."
	if shown == work.count:
		note = "The preview shows all %d parts." % shown
	elif shown >= 0:
		note = "The preview shows %d of %d parts." % [shown, work.count]
	_summary.text = note + " Large builds use memory. Cancel at any time before placement."
	_fill.size = Vector2(0, 5)
	$Build.show()
	Fields.focus_order([$Cancel, $Build])
	show()
	$Cancel.grab_focus()


func _begin() -> void:
	$Build.hide()
	Fields.focus_order([$Cancel])
	$Cancel.grab_focus()
	_summary.text = "The design will change only when every part is ready."
	set_process(true)


func cancel() -> void:
	_job = null
	set_process(false)
	hide()


func _process(delta: float) -> void:
	var deadline := Time.get_ticks_usec() + int(delta * 500000)
	while _job.prepare_one():
		if Time.get_ticks_usec() > deadline:
			_title.text = "Preparing %d of %d parts" % [_job.prepared(), _job.count]
			_fill.size.x = 510.0 * _job.prepared() / _job.count
			return
	var work := _job
	cancel()
	prepared.emit(work)


func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		cancel()
		get_viewport().set_input_as_handled()

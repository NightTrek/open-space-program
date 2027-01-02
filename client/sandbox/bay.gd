extends "res://client/drafting/builder.gd"
## Each sandbox bay resumes its own work. The original editor's orientation
## change remains available as a separate operation on a copy.
const Plan = preload("res://core/drafting/plan.gd")
signal sheet_changed
var active_sheet: Control


func _ready() -> void:
	# The builder creates Assemblies and Load paths only on their first visit.
	child_entered_tree.connect(_watch_sheet)
	super()


func _watch_sheet(child: Node) -> void:
	if child not in [popup, batch, _assemblies, _view]:
		return
	var sheet := child as Control
	sheet.focus_behavior_recursive = FOCUS_BEHAVIOR_ENABLED
	sheet.visibility_changed.connect(_sheet_visibility.bind(sheet))
	# Load paths enters the tree already visible.
	sheet.ready.connect(_sheet_visibility.bind(sheet))


func _sheet_visibility(sheet: Control) -> void:
	if not sheet.is_node_ready():
		return
	if sheet.is_visible_in_tree():
		active_sheet = sheet
	elif active_sheet == sheet:
		active_sheet = null
	else:
		return
	sheet_changed.emit()
	if sheet == _view:
		if active_sheet:
			_view.get_node("Back").grab_focus()
		elif $Analysis.is_visible_in_tree():
			$Analysis.grab_focus()
	elif sheet == batch and not active_sheet and $Inspector/Commit.is_visible_in_tree():
		$Inspector/Commit.grab_focus()


func present(store) -> void:
	# Restore can leave the very same part under a held pointer. Its press
	# belongs to the outgoing design, even when the row needs no new part.
	if inspector.bench != null and inspector.bench != store.bench:
		for row in shelf.get_children():
			if row is Shelf.Row:
				row.cancel_press()
	# A previous vehicle's search or placement stage must not silently
	# affect the first attachment on a different design.
	shelf.reset_filters()
	super.present(store)
	inspector.reset_placement()


func change_bay(bay: String) -> void:
	if bay == library.bench.bay:
		return
	if not library.visit_bay(bay):
		message.emit(library.reason)
		return
	present(library)


func new_design() -> void:
	_action("blank", library.bench.bay)


func rotate_copy() -> void:
	if not library.bench.selected:
		message.emit("Add a part to rotate this design.")
		return
	if library.dirty() and not library.file(true):
		message.emit(library.reason)
		return
	# Start a fresh edit history. Undo on this copy cannot mutate the source.
	var copy := Plan.new()
	if not copy.restore(library.bench.snapshot()):
		message.emit(copy.reason)
		return
	copy.switch_bay()
	library.bench = copy
	library.current = 0
	present(library)
	message.emit("Copy ready in the other bay.")

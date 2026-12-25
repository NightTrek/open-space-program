extends "res://client/drafting/builder.gd"
## Each sandbox bay resumes its own work. The original editor's orientation
## change remains available as a separate operation on a copy.
const Plan = preload("res://core/drafting/plan.gd")


func present(store) -> void:
	# A previous vehicle's search or placement stage must not silently
	# affect the first attachment on a different design.
	shelf.get_node("Search").clear()
	shelf.get_node("Category").select(0)
	shelf.get_node("Fuel").select(0)
	shelf.category = ""
	shelf.propellant = ""
	shelf.pinned = false
	shelf.start = 0
	super.present(store)
	inspector._reset()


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

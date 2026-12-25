extends "res://client/workspaces/section.gd"
## Translate navigation and archive requests. This section does not borrow
## the fleet's inventory, clock or budget while testing a prototype.
const Workshop = preload("res://core/flightline/workshop.gd")
const Checkpoint = preload("res://client/flightline/checkpoint.gd")
const Builder = preload("res://client/drafting/builder.gd")
const FlightDesk = preload("res://client/flightline/deck.gd")
var session: Workshop


func routes() -> Array:
	return ["Workshop", "Vertical", "Horizontal", "Range"]


func prepare(id: String, _fleet: RefCounted) -> String:
	if not session:
		session = Workshop.new()
	if id == "Range" and not session.line.active():
		message.emit("Roll out a design or restore a workshop save.")
		id = "Workshop"
	if id in ["Vertical", "Horizontal"]:
		if not session.library.visit_bay(id.to_lower()):
			message.emit(session.library.reason)
		id = "Workshop"
	if not views.has(id):
		if id == "Workshop":
			var bay := Builder.new()
			bay.message.connect(message.emit)
			bay.rollout.connect(_launch)
			bay.resume_range.connect(navigate.emit.bind("Range"))
			bay.backup.connect(restore_previous.emit)
			page(id, bay)
		else:
			var desk := FlightDesk.new()
			desk.navigate.connect(navigate.emit)
			desk.message.connect(message.emit)
			page(id, desk)
	return id


func _launch(design: Dictionary) -> void:
	if design != session.library.bench.snapshot():
		message.emit("The design changed. Check the current workbench.")
		return
	if session.rollout():
		navigate.emit("Range")
	else:
		message.emit(session.reason)


func present(id: String) -> void:
	if id == "Range":
		views.Range.present(session)
	else:
		views.Workshop.present(session.library)


func checkpoint_label() -> String:
	return "Workshop"


func write(path: String) -> bool:
	return Checkpoint.write(path + ".workshop", session)


func read(path: String, backup: bool) -> String:
	var name := path + ".workshop" + (".bak" if backup else "")
	if not Checkpoint.read(name, session):
		return ""
	return "Range" if session.line.active() else "Workshop"


func caption() -> String:
	return "RANGE   /   " + preload("res://client/program/palette.gd").clock(session.line.clock_s)

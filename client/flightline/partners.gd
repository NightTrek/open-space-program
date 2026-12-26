extends RefCounted
## Pick a pair without selecting, configuring or advancing a live vehicle.
## Practice uses portable plans. Live previews only read the primary states.
const Workshop = preload("res://core/flightline/workshop.gd")
const Pair = preload("res://core/berthing/pair.gd")
var practice := true
var rows := []
var selected := [0, 0]
var ports := [0, 0]
var warning := ""


func _plan(label: String, data: Dictionary) -> void:
	rows.append({"label": label + "   /   " + data.name, "design": data, "id": 0, "port": 0})


func _prefer(row: Dictionary, side: int) -> bool:
	if row.busy:
		return false
	var fittings := Pair.capabilities(row.craft)
	return not fittings.ports.is_empty() and (side == 1 or fittings.installed_jets > 0)


func _init(workshop: Workshop, examples: bool) -> void:
	practice = examples
	if practice:
		_plan("Kit", Pair.Kit.blueprint(true).snapshot())
		_plan("Kit", Pair.Kit.blueprint(false).snapshot())
		_plan("Bench", workshop.library.bench.snapshot())
		for id in workshop.library.files:
			_plan("Design %d" % id, workshop.library.files[id])
		for flight in workshop.line.flights:
			_plan("Copy %02d" % flight.id, flight.blueprint)
		selected[1] = 1
		return
	var line := workshop.line
	for flight in line.flights:
		var title := "Flight %02d   /   %s" % [flight.id, flight.blueprint.name]
		rows.append({"label": title, "id": flight.id, "craft": flight.bodies[0],
			"busy": line.berthing(flight.id) != null, "port": 0})
	if rows.is_empty():
		return
	selected[0] = line.selected
	if not _prefer(rows[selected[0]], 0):
		var other := rows.find_custom(func(row): return _prefer(row, 0))
		if other >= 0:
			selected[0] = other
	selected[1] = (selected[0] + 1) % rows.size()
	for i in rows.size():
		if i != selected[0] and _prefer(rows[i], 1):
			selected[1] = i
			break


func report(side: int) -> Dictionary:
	var row: Dictionary = rows[selected[side]]
	return Pair.fittings(row.design) if practice else Pair.capabilities(row.craft)


func choice(side: int) -> Dictionary:
	var row: Dictionary = rows[selected[side]].duplicate()
	row.port = ports[side]
	return row


func preview(setup: Dictionary) -> Pair:
	warning = ""
	var a := choice(0)
	var b := choice(1)
	var trial := Pair.new()
	if not practice:
		if a.id == b.id:
			warning = "Select two different launches. Practice docking can add a new pair."
		elif a.busy or b.busy:
			warning = "One of these vehicles belongs to an approach. Open docking from Flights to inspect it."
		elif not trial.bind(a.craft, b.craft, a.port, b.port):
			warning = trial.reason
	elif not trial.prepare(a.design, b.design, a.port, b.port, setup):
		warning = trial.reason
	return null if warning else trial

extends RefCounted
## The shelf menu needs labels and filter metadata. Only opening a row
## needs a traversal of its members and exposed sockets.
const Library = preload("res://core/drafting/library.gd")


static func fixture() -> Library:
	var shelf := Library.new()
	for i in 129:
		shelf.capture_assembly("Launch stack %03d" % i, 1)
	shelf.example("swift")
	for i in 128:
		shelf.capture_assembly("Research craft %03d" % i, 1)
	return shelf


static func verify(t) -> void:
	t.check("index.empty", Library.new().assembly_index(), [])
	var shelf := fixture()
	var before := shelf.snapshot()
	var rows := shelf.assembly_index()
	t.check("index.count", rows.size(), 257)
	t.check("index.first", rows[0].id == 1 and rows[0].bay == "vertical" and rows[0].count > 1, true)
	t.check("index.last", rows.back().id == 257 and rows.back().bay == "horizontal" and rows.back().count > 1, true)
	var labels := shelf.assemblies()
	var valid := true
	for label in labels:
		valid = valid and not label.ports.is_empty() and not label.mates.is_empty()
		label.erase("ports")
		label.erase("mates")
	t.check("index.complete", valid and labels == rows, true)
	t.check("index.keys", rows.all(func(row):
		return row.size() == 8 and row.has_all(["id", "name", "bay", "count", "root", "part_id", "mass_kg", "mate"])), true)
	rows[0].mass_kg = 0.0
	rows[1].name = "Edited by caller"
	rows[2].terms = ["temporary", "search", "terms"]
	rows.reverse()
	rows.pop_back()
	t.check("index.detached", shelf.assembly_index() == labels, true)
	t.check("index.no_edits", shelf.snapshot() == before, true)
	var loaded := Library.new()
	t.check("index.reopened", loaded.restore(before) and loaded.assembly_index() == labels, true)
	t.check("index.unavailable", loaded.remove_assembly(129) and loaded.assembly(129).is_empty(), true)
	t.check("index.reuse", loaded.capture_assembly("Research craft 127", 1), 258)
	var changed := loaded.assembly_index()
	t.check("index.gap", changed.size() == 257 and changed[128].id == 130 and changed.back().id == 258, true)
	t.check("index.selection", loaded.assembly(changed[128].id).parts.size(), changed[128].count)
	t.check("index.independent", shelf.assembly_index() == labels, true)

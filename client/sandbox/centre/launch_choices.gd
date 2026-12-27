extends RefCounted
## A short-lived set of detached revisions. File order, titles and button
## positions are presentation details. Recheck the actual source at rollout.
const Workshop = preload("res://core/flightline/workshop.gd")
const Library = Workshop.Library

var site: Dictionary
var rows: Array[Dictionary] = []
var reason := ""
var _session: Workshop
var _book: Library
var _line: Workshop.Runway
var _bench: Library.Plan
var _examples := Library.new()


func _init(session: Workshop) -> void:
	_session = session
	_book = session.library
	_line = session.line
	_bench = _book.bench
	site = session.launch_site()
	var current := _bench.snapshot()
	# Selecting a part changes the workshop record, not the vehicle.
	# Rollout still revalidates the complete preview, including selection.
	var edited := false
	if _book.files.has(_book.current):
		var filed: Dictionary = _book.files[_book.current]
		edited = current.name != filed.name or current.bay != filed.bay or current.parts != filed.parts
	rows.append({"key": "Bench", "source": "Current bench" + ("   ·   Edited" if edited else ""),
		"data": current})
	var ids := _book.files.keys()
	ids.reverse()
	for id in ids:
		var saved: Dictionary = _book.files[id]
		rows.append({"key": "Filed%d" % id, "source": "Filed %02d" % id, "file": id,
			"original": saved, "data": saved.duplicate(true)})
	for key in Library.EXAMPLES:
		rows.append({"key": "Example_" + key, "source": "Example", "example": key, "data": _example(key)})


func _example(key: String) -> Dictionary:
	# example() replaces the bench. Use a private library even for previews.
	return _examples.bench.snapshot() if _examples.example(key) else {}


func resolve(session: Workshop, index: int) -> Dictionary:
	if session != _session or session.library != _book or session.line != _line:
		reason = "The session changed. Reopen the chooser."
		return {}
	if session.launch_site() != site:
		reason = "The launch point changed. Reopen the chooser."
		return {}
	var row := rows[index]
	var live := {}
	if row.has("file"):
		var file = _book.files.get(row.file)
		if is_same(file, row.original):
			live = file.duplicate(true)
	elif row.has("example"):
		live = _example(row.example)
	elif _book.bench == _bench:
		live = _bench.snapshot()
	if live.is_empty() or live != row.data:
		reason = "The design changed or was removed. Reopen the chooser."
		return {}
	reason = ""
	return live

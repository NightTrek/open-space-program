extends SceneTree
## Exercise real files in a private directory. Only the read handle at the
## selected operation is varied. No process-wide permissions or save paths.
const Checkpoint = preload("res://client/flightline/checkpoint.gd")
const Archive = preload("res://client/program/archive.gd")
const Workshop = Checkpoint.Workshop
const Local = Checkpoint.Local
const Wire = Local.Wire
var count := 0
var failed := false
var reached := 0
var directory: DirAccess


func check(id: String, actual: bool, expected := true) -> void:
	var ok := actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "ROTATION." + id, "ok": ok, "actual": actual, "expected": expected}))


func _put(path: String, bytes: PackedByteArray) -> bool:
	var stream := FileAccess.open(path, FileAccess.WRITE)
	if not stream:
		return false
	var ok := stream.store_buffer(bytes)
	stream.close()
	return ok and FileAccess.get_file_as_bytes(path) == bytes


func _encoded(data: Dictionary) -> PackedByteArray:
	return JSON.stringify(Wire.encode(data), "", true, true).to_utf8_buffer()


func _open(path: String, flags: int, selected: String, operation: String) -> FileAccess:
	if path != selected:
		return FileAccess.open(path, flags)
	if operation == "unknown":
		# Simulate an inconclusive open. No handle was returned, but the
		# reported status does not establish that the file is missing.
		var file := FileAccess.open(path + ".tmp", flags)
		if file and FileAccess.get_open_error() == OK:
			file.close()
			reached += 1
		return null
	if operation == "open":
		var missing := FileAccess.open(path + ".absent", flags)
		if missing == null and FileAccess.get_open_error() == ERR_FILE_NOT_FOUND:
			reached += 1
		return missing
	if operation == "short":
		# The real get_buffer(length) now reaches EOF one byte early. For
		# the padded primary the missing byte is whitespace, so JSON alone passes.
		var file := FileAccess.open(path, flags)
		if file and file.get_length() > 0:
			file.seek(1)
			if file.get_position() == 1:
				reached += 1
		return file
	# Simulate a copy that reported success with different, still valid
	# bytes. The leading tab changes into a space in the staged copy only.
	if operation != "alter" or not path.ends_with(".bak.tmp"):
		return null
	var stage := FileAccess.open(path, FileAccess.READ_WRITE)
	if stage:
		if stage.get_8() == 9:
			stage.seek(0)
			if stage.store_8(32):
				reached += 1
		stage.close()
	return FileAccess.open(path, flags)


func _interrupt(path: String, label: String, suffix: String, operation: String,
		a: PackedByteArray, b: PackedByteArray, c: Workshop) -> void:
	check(label + ".seed", _put(path, a) and _put(path + ".bak", b))
	reached = 0
	var accept := Local._write(path, c.snapshot(), Checkpoint._valid, _open.bind(path + suffix, operation))
	check(label + ".observed", reached == 1)
	check(label + ".decline", accept, false)
	check(label + ".original", FileAccess.get_file_as_bytes(path) == a)
	check(label + ".prior", FileAccess.get_file_as_bytes(path + ".bak") == b)
	# Retry the unmodified public writer with whatever scratch files remain.
	check(label + ".retry", Checkpoint.write(path, c))
	check(label + ".new", FileAccess.get_file_as_bytes(path) == _encoded(c.snapshot()))
	check(label + ".previous", FileAccess.get_file_as_bytes(path + ".bak") == a)


func _range(path: String) -> void:
	var primary := Workshop.new()
	var old := Workshop.new()
	var next := Workshop.new()
	check("range.aircraft", primary.library.example("swift") and primary.library.file(true) > 0)
	check("range.rocket", old.library.example("dart"))
	next.library.bench.rename_design("Arc β")
	check("range.launch", next.rollout() and next.line.command("stage") and next.line.command("throttle", 0.875))
	check("range.advance", next.line.advance(10.375 / 120.0))
	var a := "\t".to_utf8_buffer() + _encoded(primary.snapshot())
	var b := _encoded(old.snapshot())
	# A failed read alone does not establish that this is a first save.
	var accepted := Local._write(path, old.snapshot(), Checkpoint._valid, _open.bind(path, "unknown"))
	check("first.observed", reached == 1)
	check("first.decline", accepted, false)
	check("first.still_absent", FileAccess.file_exists(path), false)
	check("first.save", Checkpoint.write(path, old))
	check("first.exact", FileAccess.get_file_as_bytes(path) == b)
	check("first.no_backup", FileAccess.file_exists(path + ".bak"), false)
	for operation in ["open", "short"]:
		_interrupt(path, "primary." + operation, "", operation, a, b, next)
		_interrupt(path, "pending." + operation, ".tmp", operation, a, b, next)
		_interrupt(path, "copy." + operation, ".bak.tmp", operation, a, b, next)
	# Remove the opening brace instead of a tab. Treating the partial read
	# as a complete invalid record would silently skip backup rotation.
	_interrupt(path, "primary.truncated", "", "short", _encoded(primary.snapshot()), b, next)
	_interrupt(path, "copy.changed", ".bak.tmp", "alter", a, b, next)
	# A directory in the temporary slot causes a real write-open failure.
	check("pending.block", DirAccess.make_dir_absolute(path + ".tmp") == OK)
	check("pending.write", Checkpoint.write(path, old), false)
	check("pending.intact", FileAccess.get_file_as_bytes(path) == _encoded(next.snapshot()))
	check("pending.history", FileAccess.get_file_as_bytes(path + ".bak") == a)
	check("pending.unblock", DirAccess.remove_absolute(path + ".tmp") == OK)
	var restored := Workshop.new()
	check("range.current", Checkpoint.read(path, restored) and restored.snapshot() == next.snapshot())
	check("range.previous", Checkpoint.read(path + ".bak", restored) and restored.snapshot() == primary.snapshot())

	var bad := primary.snapshot()
	bad.line.clock_s = -1.0
	var invalid := {"empty": PackedByteArray(), "torn": "{".to_utf8_buffer(), "semantic": _encoded(bad)}
	for kind in invalid:
		check(kind + ".seed", _put(path, invalid[kind]) and _put(path + ".bak", b))
		check(kind + ".refused", Checkpoint.read(path, restored), false)
		check(kind + ".unchanged", restored.snapshot() == primary.snapshot())
		check(kind + ".write", Checkpoint.write(path, next))
		check(kind + ".published", FileAccess.get_file_as_bytes(path) == _encoded(next.snapshot()))
		check(kind + ".kept", FileAccess.get_file_as_bytes(path + ".bak") == b)


func _program(path: String) -> void:
	# The other client of Local keeps older, unwrapped JSON generations.
	var original := FileAccess.get_file_as_bytes("res://tests/fixtures/restoration/v1.json")
	var backup := FileAccess.get_file_as_bytes("res://tests/fixtures/restoration/v2.json")
	check("program.seed", _put(path, original) and _put(path + ".bak", backup))
	var fleet := Archive.Fleet.new()
	check("program.read", fleet.restore(Archive.read(path)))
	fleet.advance(0.125)
	var incoming := fleet.snapshot()
	reached = 0
	check("program.decline", Local._write(path, incoming, Archive._valid, _open.bind(path, "short")), false)
	check("program.observed", reached == 1)
	check("program.original", FileAccess.get_file_as_bytes(path) == original)
	check("program.backup", FileAccess.get_file_as_bytes(path + ".bak") == backup)
	check("program.retry", Archive.write(path, incoming))
	check("program.current", Archive.read(path) == incoming)
	check("program.prior", FileAccess.get_file_as_bytes(path + ".bak") == original)


func _initialize() -> void:
	directory = DirAccess.create_temp("rotation")
	check("private", directory != null)
	if directory:
		var root_path := directory.get_current_dir()
		_range(root_path.path_join("range"))
		_program(root_path.path_join("program"))
	print("DONE ", count)
	quit(1 if failed else 0)

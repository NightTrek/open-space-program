extends RefCounted

const Wire = preload("res://core/storage/wire.gd")
const Fleet = preload("res://core/program/fleet.gd")


static func read(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK:
		return null
	return Wire.decode(parser.data)


static func write(path: String, data: Dictionary) -> bool:
	var exact = Wire.encode(data)
	if exact == null:
		return false
	var temp := path + ".tmp"
	var stream := FileAccess.open(temp, FileAccess.WRITE)
	if not stream:
		return false
	var json := JSON.stringify(exact, "", true, true)
	stream.store_string(json)
	stream.flush()
	var ok := stream.get_error() == OK
	stream.close()
	if not ok or FileAccess.get_file_as_string(temp) != json or not Fleet.new().restore(read(temp)):
		return false
	if FileAccess.file_exists(path):
		var backup := path + ".bak"
		# Never rotate a malformed or semantically invalid save over a working backup.
		if Fleet.new().restore(read(path)):
			if DirAccess.copy_absolute(path, backup + ".tmp") != OK:
				return false
			if DirAccess.rename_absolute(backup + ".tmp", backup) != OK:
				return false
	return DirAccess.rename_absolute(temp, path) == OK

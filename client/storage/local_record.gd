extends RefCounted

const Wire = preload("res://core/storage/wire.gd")


# null means we could not read the file. Even zero bytes are a complete
# observation when that is the measured size of a readable file.
static func _bytes(file: FileAccess) -> Variant:
	if file == null:
		return null
	var count := file.get_length()
	if count < 0 or file.get_error() != OK:
		file.close()
		return null
	var bytes := file.get_buffer(count)
	var complete := file.get_error() == OK and bytes.size() == count \
		and file.get_length() == count and file.get_error() == OK
	file.close()
	return bytes if complete else null


static func _decode(bytes: Variant) -> Variant:
	if bytes == null:
		return null
	var parser := JSON.new()
	if parser.parse(bytes.get_string_from_utf8()) != OK:
		return null
	return Wire.decode(parser.data)


static func read(path: String) -> Variant:
	return _decode(_bytes(FileAccess.open(path, FileAccess.READ)))


static func write(path: String, data: Dictionary, validator: Callable) -> bool:
	return _write(path, data, validator, FileAccess.open)


static func _write(path: String, data: Dictionary, validator: Callable, open_read: Callable) -> bool:
	var exact = Wire.encode(data)
	if exact == null:
		return false
	var temp := path + ".tmp"
	var stream := FileAccess.open(temp, FileAccess.WRITE)
	if not stream:
		return false
	var json := JSON.stringify(exact, "", true, true)
	var stored := stream.store_string(json)
	stream.flush()
	var ok := stream.get_error() == OK
	stream.close()
	if not ok or not stored:
		return false
	var pending = _bytes(open_read.call(temp, FileAccess.READ))
	if pending != json.to_utf8_buffer() or not validator.call(_decode(pending)):
		return false

	# A missing slot allows a first save. A failed read of an existing
	# checkpoint must not authorize its replacement.
	var known := FileAccess.file_exists(path)
	var primary: FileAccess = open_read.call(path, FileAccess.READ)
	if primary == null:
		if known or FileAccess.get_open_error() != ERR_FILE_NOT_FOUND:
			return false
	else:
		var previous = _bytes(primary)
		if previous == null:
			return false
		# Never rotate a malformed or semantically invalid save over a working backup.
		if validator.call(_decode(previous)):
			var backup := path + ".bak"
			if DirAccess.copy_absolute(path, backup + ".tmp") != OK:
				return false
			if _bytes(open_read.call(backup + ".tmp", FileAccess.READ)) != previous:
				return false
			if DirAccess.rename_absolute(backup + ".tmp", backup) != OK:
				return false
	return DirAccess.rename_absolute(temp, path) == OK

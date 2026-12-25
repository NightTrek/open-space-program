extends RefCounted

const Mission = preload("res://core/mission.gd")


static func save_to(path: String, mission) -> bool:
	var temp := path + ".tmp"
	var stream := FileAccess.open(temp, FileAccess.WRITE)
	if not stream:
		return false
	stream.store_string(JSON.stringify(mission.snapshot()))
	stream.flush()
	var ok := stream.get_error() == OK
	stream.close()
	if not ok or read_from(temp) == null:
		return false
	return DirAccess.rename_absolute(temp, path) == OK


static func read_from(path: String):
	var stream := FileAccess.open(path, FileAccess.READ)
	if not stream or stream.get_length() > 4096:
		return null
	var parser := JSON.new()
	if parser.parse(stream.get_as_text()) != OK:
		return null
	return Mission.restore(parser.data)

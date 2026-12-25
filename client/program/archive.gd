extends RefCounted
## The filesystem adapter rotates only a checkpoint valid for the active domain.
const Local = preload("res://client/storage/local_record.gd")
const Fleet = preload("res://core/program/fleet.gd")


static func read(path: String) -> Variant:
	return Local.read(path)


static func _valid(data: Variant) -> bool:
	return Fleet.new().restore(data)


static func write(path: String, data: Dictionary) -> bool:
	return Local.write(path, data, _valid)

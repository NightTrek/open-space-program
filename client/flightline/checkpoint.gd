extends RefCounted

const Workshop = preload("res://core/flightline/workshop.gd")
const Local = preload("res://client/storage/local_record.gd")


static func read(path: String, workshop: Workshop) -> bool:
	return workshop.restore(Local.read(path))


static func _valid(data: Variant) -> bool:
	return Workshop.new().restore(data)


static func write(path: String, workshop: Workshop) -> bool:
	return Local.write(path, workshop.snapshot(), _valid)

extends RefCounted

const Workshop = preload("res://core/flightline/workshop.gd")
const Local = preload("res://client/storage/local_record.gd")


static func read(path: String, workshop: Workshop) -> bool:
	return workshop.restore(Local.read(path))


static func _valid(data: Variant) -> bool:
	return Workshop.new().restore(data)


static func write(path: String, workshop: Workshop, held_axes: Array = []) -> bool:
	var data := workshop.snapshot()
	if held_axes:
		# Rehearse only the missing key releases. The real command also
		# refreshes derived readouts and invalidates a coast anchor.
		var copy := Workshop.new()
		if not copy.restore(data) or copy.line.control_owner() not in ["manual", "detached"]:
			return false
		for axis in held_axes:
			if axis not in ["pitch", "roll", "yaw"] or not copy.line.command(axis, 0.0):
				return false
		data = copy.snapshot()
	return Local.write(path, data, _valid)

extends RefCounted
## Keep a piece's frame attached to its own history. Mass parameter and
## radius describe physics and need not uniquely identify a world.
const Reference = preload("res://core/astrodynamics/reference.gd")
const Frames = preload("res://core/astrodynamics/navigation_frames.gd")
const Craft = preload("res://core/rigid/craft.gd")
var _origin: Dictionary
var _pieces := {}
var _local: bool


func _init(origin: Dictionary, local: bool) -> void:
	_origin = origin.duplicate()
	_origin.version = int(_origin.version)
	_local = local
	_pieces[0] = origin.body_id


func key(piece: int) -> Dictionary:
	if _local or not _pieces.get(piece):
		return {}
	var result := _origin.duplicate()
	result.body_id = _pieces[piece]
	return result


func inherit_frame(piece: int, parent: int) -> bool:
	if _pieces.has(piece) or not _pieces.get(parent):
		return false
	_pieces[piece] = _pieces[parent]
	return true


func transition(piece: int, event: String) -> bool:
	if not _pieces.get(piece):
		return false
	if event.begins_with(Reference.PREFIX):
		# Legacy records use the gravity event's source and destination.
		# Never recover a lost event by guessing from physical constants.
		_pieces[piece] = "" if _local else Reference.successor(_pieces[piece], event)
	return not _pieces[piece].is_empty()


## Only called on a new, detached history after the assembly, owner IDs
## and event ordering have been validated by the checkpoint reader.
func replay(bodies: Array, events: Array, original: Dictionary, local_env: Dictionary) -> bool:
	var roots := []
	for body in bodies:
		var root_id := 0
		for member in body.state.parts:
			if not member.parent:
				root_id = member.id
				break
		if not root_id:
			return false
		roots.append(root_id)
	var owners := {roots[0]: 0}
	for event in events:
		var piece: int = event.body
		if event.kind == "Separated":
			# Follow the blueprint to the still-connected parent at release.
			var root_id: int = roots[piece]
			var ancestor: int = original[root_id].parent
			while ancestor and not owners.has(ancestor):
				ancestor = original[ancestor].parent
			if not ancestor or not inherit_frame(piece, owners[ancestor]):
				return false
			owners[root_id] = piece
		if not transition(piece, event.kind):
			return false
	for i in bodies.size():
		if not _pieces.has(i):
			return false
		var expected := local_env if _local else Reference.System.environment(_pieces[i])
		if bodies[i].state.environment != expected:
			return false
	return true


## A reading never advances the vehicle or reuses the pending portion of
## a tick. The two time inputs remain separate until the ephemeris call.
func sample(craft: Craft, piece: int, flight_id: int, frames: Frames.Context, target: Dictionary) -> Dictionary:
	var source := key(piece)
	if not frames.has(source) or craft.state.environment != Reference.System.environment(source.body_id):
		return {}
	var destination := target if target else source
	if not frames.has(destination):
		return {}
	var s := craft.state
	var epoch := craft.launch_epoch_s()
	var age: float = s.tick / float(s.hz)
	var reading := frames.convert(s.position_m, s.velocity_mps, source, destination, epoch, age)
	if not reading:
		return {}
	reading.merge({"flight_id": flight_id, "piece": piece, "origin": _origin.duplicate(),
		"primary": source, "frame": frames.key(destination.body_id), "date_origin": frames.date_origin,
		"launch_epoch_s": epoch, "solved_age_s": age, "pending_s": s.partial_tick / float(s.hz)})
	return reading

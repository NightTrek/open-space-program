extends RefCounted
## A proposed connection owns a detached source branch in parent-first order.
## Each preview samples the requested angles without expanding the whole ring.
## Preparing the final parts can span frames. Only Plan can publish them.
const Joints = preload("res://core/drafting/joints.gd")
const LAST_ID := 9223372036854775807
# Godot Arrays expose signed 32-bit sizes, including the saved parts array.
const ARRAY_SIZE := 2147483647

var reason := ""
var repetitions := 0
var count := 0
var _source := []
var _first := 0
var _parent := 0
var _port := ""
var _host := Transform3D.IDENTITY
var _socket := {}
var _mate := {}
var _settings := {}
var _indices := {}
var _groups := {}
var _pending := []
var _revision := 0
var _owner: WeakRef
var _pose := Transform3D.IDENTITY
var _change := Transform3D.IDENTITY


func _init(plan, revision: int, serial: int) -> void:
	_owner = weakref(plan)
	_revision = revision
	_first = serial


func _reject(error: String) -> bool:
	reason = error
	return false


func configure(source: Array, host: Dictionary, port: String, options: Dictionary, installed: int) -> bool:
	if source.is_empty():
		return _reject("Choose a part to attach.")
	_source = source.duplicate(true)
	_settings = options.duplicate(true)
	repetitions = 1 if host.is_empty() else Joints.repetitions(options)
	if repetitions < 1:
		return _reject("Enter a positive number of copies.")
	# Compare before multiplying, so neither the proposed graph size nor the
	# next unused serial can overflow even with a pasted 64-bit count.
	var available := mini(ARRAY_SIZE - installed, LAST_ID - _first)
	@warning_ignore("integer_division")
	if repetitions > available / _source.size():
		return _reject("The number of parts or next part ID cannot be represented.")
	count = repetitions * _source.size()
	if host.is_empty():
		return true
	_parent = host.id
	_port = port
	_host = host.transform
	_socket = Joints.socket(host.part_id, port)
	if port == "surface":
		var point = options.get("point_m")
		var normal = options.get("normal")
		if not point is Vector3 or not point.is_finite() or not normal is Vector3 or not normal.is_finite() or normal.is_zero_approx():
			return _reject("Pick a surface in the 3D view.")
		_socket = {"position": point, "normal": normal.normalized()}
	if _socket.is_empty():
		return _reject("This part has no such attachment point.")
	if not options.get("mate", "") is String:
		return _reject("Choose a connector.")
	_mate = Joints.connector(source[0].part_id, _socket.normal, options.get("mate", ""))
	if _mate.is_empty():
		return _reject("Choose a matching connector on the new part.")
	for index in _source.size():
		var part: Dictionary = _source[index]
		_indices[part.id] = index
		if index > 0 and part.link and not _groups.has(part.link):
			_groups[part.link] = index
	return true


func _root(index: int) -> Transform3D:
	if _parent == 0:
		return Transform3D.IDENTITY
	return Joints.pose(_host, _socket, _mate, _settings, index * TAU / repetitions)


func _part(first_id: int, offset: int, pose: Transform3D) -> Dictionary:
	var node: Dictionary = _source[offset].duplicate(true)
	node.id = first_id + offset
	node.transform = pose
	if offset == 0:
		node.parent = _parent
		node.port = _port
		node.mate = _mate.get("id", "")
		node.link = _first if repetitions > 1 else 0
	else:
		node.parent = first_id + _indices[node.parent]
		if node.link:
			node.link = first_id + _groups[node.link]
	return node


func preview(visible: int) -> Dictionary:
	var result := []
	var samples := mini(visible, repetitions)
	if reason.is_empty():
		for i in samples:
			@warning_ignore("integer_division")
			var index := i * repetitions / samples
			var pose := _root(index)
			if not pose.is_finite():
				_reject("The placement cannot be represented.")
				result.clear()
				break
			result.append(_part(_first + index * _source.size(), 0, pose))
	return {"ok": reason.is_empty(), "placements": result, "count": count,
		"repetitions": repetitions, "reason": reason}


func prepared() -> int:
	return _pending.size()


func ready() -> bool:
	return count > 0 and count == prepared() and reason.is_empty()


func prepare_one() -> bool:
	if not reason.is_empty() or prepared() >= count:
		return false
	var offset := prepared() % _source.size()
	if offset == 0:
		@warning_ignore("integer_division")
		var index := prepared() / _source.size()
		_pose = _root(index)
		if _source.size() > 1:
			_change = _pose * _source[0].transform.inverse()
	else:
		_pose = _change * _source[offset].transform
	if not _pose.is_finite():
		return _reject("The placement cannot be represented.")
	_pose.basis = _pose.basis.orthonormalized()
	_pending.append(_part(_first + prepared() - offset, offset, _pose))
	return true


func belongs_to(plan, revision: int) -> bool:
	return _owner.get_ref() == plan and _revision == revision


func take(plan, revision: int) -> Array:
	if not ready() or not belongs_to(plan, revision):
		return []
	var parts := _pending
	_pending = []
	_revision = -1
	return parts

extends RefCounted
## Body targets in one navigation edition. Menu positions and display
## labels never replace the local string ID or its complete frame key.
const Frames = preload("res://core/astrodynamics/navigation_frames.gd")
var _frames: Frames.Context
var _reason := ""
var _home := ""
var _root := ""
var _from_home := ""
var _order: Array[String] = []

var ok: bool:
	get: return _frames != null
var reason: String:
	get: return _reason
var home_id: String:
	get: return _home
var root_id: String:
	get: return _root


func _init(frames: Frames.Context, home: Dictionary) -> void:
	if not frames:
		_reason = "Supply a navigation context."
		return
	if not frames.ok:
		_reason = frames.reason
		return
	if not frames.has(home):
		_reason = "Choose a home body from this navigation edition."
		return
	_frames = frames
	var root := frames.root()
	_root = root.body_id
	_home = home.body_id
	_from_home = _home
	# Walk home first, then the remaining branches in the context's
	# sibling order. Skip the home subtree at its original position,
	# even when the home body is several levels below the root.
	var pending: Array[Dictionary] = []
	if _home != _root:
		pending = frames.children(root)
		pending.reverse()
	pending.append(home)
	while pending:
		var body: Dictionary = pending.pop_back()
		if body.body_id == _home and not _order.is_empty():
			continue
		_order.append(body.body_id)
		var children := frames.children(body)
		if body.body_id == _home and children:
			_from_home = children[0].body_id
		children.reverse()
		pending.append_array(children)
	if _root != _home:
		_order.append(_root)
	_order.make_read_only()


func ids() -> Array[String]:
	return _order.duplicate()


func suggested(primary_id: String) -> String:
	return _from_home if primary_id == _home else _home


## Picker metadata may also contain integer flight references. A number
## is never a body ID, even in a catalogue with a body named "0".
func key(body_id: Variant) -> Dictionary:
	return _frames.key(body_id) if ok and body_id is String else {}


func keys() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for body_id in _order:
		result.append(_frames.key(body_id))
	return result


func has(body_id: Variant) -> bool:
	return not key(body_id).is_empty()


func id(identity: Variant) -> String:
	return identity.body_id if ok and _frames.has(identity) else ""


func label(body_id: Variant) -> String:
	if not has(body_id):
		return ""
	var title := String(body_id).capitalize()
	return title if title else body_id

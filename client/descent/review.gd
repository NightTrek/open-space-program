extends RefCounted
## A preview belongs to the exact hardware, controls and clock it flew.
## Once armed, the same schedule may consume leading nodes. Draft edits
## or a delayed manual start invalidate the forecast without touching burns.
const Craft = preload("res://core/rigid/craft.gd")
var _source := {}
var _launch_epoch_s := 0.0
var _loaded := []
var _flying := false


func capture(ship: Craft) -> void:
	_source = ship.snapshot()
	_launch_epoch_s = ship.launch_epoch_s()
	_loaded = []
	_flying = false


func accept(nodes: Array) -> void:
	_loaded = nodes.duplicate(true)
	_flying = false


func current(ship: Craft, queue: Dictionary) -> bool:
	if ship.launch_epoch_s() != _launch_epoch_s:
		return false
	if not _loaded:
		return _source == ship.snapshot()
	var rest: Array = queue.get("nodes", [])
	if not rest or rest.size() > _loaded.size():
		return false
	if not queue.armed:
		_flying = false
		return rest == _loaded and ship.snapshot() == _source
	# Arming elsewhere after leaving this page must not revive an old
	# forecast. Observe one matching start before accepting later ticks.
	if not _flying:
		if rest != _loaded or ship.snapshot() != _source:
			return false
		_flying = true
	return rest == _loaded.slice(_loaded.size()-rest.size())

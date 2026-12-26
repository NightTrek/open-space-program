extends "res://client/maneuvers/lens.gd"
## Picking, camera controls and signed handle manipulation in local pixels.
const Ink = preload("res://client/maneuvers/ink.gd")
const KEYS := ["forward_mps","outward_mps","normal_mps"]
const AXES := ["forward","outward","normal"]
const TAGS := ["P","R","N"]
const TINT := [Color("76f2c5"),Color("ffb563"),Color("ca9afe")]
var desk
var result := {}
var base := []
var probe := {}
var handles := []
var marker := {}
var future := PackedVector2Array()
var present_pos := []
var peer_pos := []
var tag := ""
var _ink := Ink.new()
var _held := MOUSE_BUTTON_NONE
var _start := Vector2.ZERO
var _moved := false
var _pull := {}
var _begin := 0.0


func _ready() -> void:
	super()
	_ink.size = size
	_ink.plot = self
	_ink.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_ink)
	visibility_changed.connect(_release)


func _release() -> void:
	probe = {}
	_held = MOUSE_BUTTON_NONE
	_pull = {}


func _paths() -> Array:
	return [base,result.get("points",[]),result.get("companion",[])]


func observe(state: Dictionary, peer, label: String) -> void:
	present_pos = state.position_m
	peer_pos = peer.state.position_m if peer else []
	tag = label
	_ink.queue_redraw()


func receive(state: Dictionary, data: Dictionary, focus_id: String, frame: bool, update_state: bool) -> void:
	var origin: float = desk.ship.launch_epoch_s() if desk and desk.ship else 0.0
	result = data
	probe = {}
	if update_state or frame or base.is_empty():
		coast.read(state, origin)
		base = coast.curve(176)
	set_world(state, coast.world_s)
	marker = {}
	for row in result.get("nodes",[]):
		if row.id==focus_id:
			marker = row
			break
	if frame or _reference.is_empty():
		focus(state, _paths(), origin)
	elif update_state:
		_paint()
	_layout()


func frame_all() -> void:
	if coast.initial.is_empty():
		return
	_mode = 0
	angles = INITIAL
	_reference = coast.normal
	_orient()
	fit(_paths())
	_layout()


func next_view() -> void:
	cycle(_paths())
	_layout()


func _layout() -> void:
	future.clear()
	for sample in result.get("points",[]):
		future.append(project(sample.position_m))
	handles = []
	if marker:
		_arrange()
	_ink.queue_redraw()


func _arrange() -> void:
	var p := project(marker.position_m)
	if not Rect2(Vector2.ZERO,size).has_point(p):
		return
	for i in AXES.size():
		var depth := project_axis(marker.axes[AXES[i]])
		if depth.length_squared()<1e-8:
			continue
		for polarity: float in [1.0,-1.0]:
			var unit := depth.normalized()
			var sign := "+" if polarity>0.0 else "−"
			var best := {}
			for reach: float in [74,108,140,51,39]:
				var knob := p+unit*polarity*reach
				if not Rect2(Vector2(15,51),size-Vector2(30,99)).has_point(knob):
					continue
				var conflict := false
				for old in handles:
					if knob.distance_squared_to(old.at)<31.0*31.0:
						conflict = true
						break
				if not conflict:
					best = {"at":knob,"unit":unit,"key":KEYS[i],"axis":i,"tag":TAGS[i]+sign}
					break
			if best:
				handles.append(best)


func handle(key: String) -> Dictionary:
	for item in handles:
		if item.key==key:
			return item
	return {}


func _knob(p: Vector2) -> Dictionary:
	for item in handles:
		if item.at.distance_squared_to(p)<=16*16:
			return item
	return {}


func _pick_node(p: Vector2) -> String:
	var distance := 13.0
	var id := ""
	for sample in result.get("nodes",[]):
		var d := p.distance_to(project(sample.position_m))
		if d<distance and sample.id!="draft":
			id = sample.id
			distance = d
	return id


func nearest(p: Vector2) -> Dictionary:
	var distance := 13.0
	var sample := {}
	for i in range(1,future.size()):
		var a := future[i-1]
		var d := future[i]-a
		if d.length_squared()<1e-8:
			continue
		var u := clampf((p-a).dot(d)/d.length_squared(),0.0,1.0)
		var dist := p.distance_to(a+d*u)
		if dist>=distance:
			continue
		var left: Dictionary = result.points[i-1]
		var right: Dictionary = result.points[i]
		var epoch := lerpf(left.epoch_s,right.epoch_s,u)
		var h := lerpf(left.get("altitude_m", F.norm(left.position_m) - coast.radius_m),
			right.get("altitude_m", F.norm(right.position_m) - coast.radius_m), u)
		if left.get("primary") != right.get("primary"):
			# A change of local altitude origin is a discontinuity.
			h = left.altitude_m if u < 1.0 else right.altitude_m
		distance = dist
		sample = {"at":a+d*u,"epoch_s":epoch,"altitude_m":h}
	return sample


func _motion(local: InputEventMouseMotion, p: Vector2) -> bool:
	if not _held:
		var old := probe
		probe = nearest(p) if Rect2(Vector2.ZERO,size).has_point(p) and _knob(p).is_empty() else {}
		if old!=probe:
			_ink.queue_redraw()
		return false
	_moved = _moved or _start.distance_to(p)>3
	if not _moved:
		return true
	if _pull:
		var factor := 0.1 if local.shift_pressed else (10.0 if local.ctrl_pressed else 1.0)
		desk.drag_component(_pull.key,_begin+factor*(p-_start).dot(_pull.unit))
	elif _held==MOUSE_BUTTON_LEFT:
		turn(local.relative)
		desk.camera_changed()
		_layout()
	else:
		slide(local.relative)
		_layout()
	return true


func _click(p: Vector2) -> void:
	var id := _pick_node(p)
	if id!="":
		desk.pick_node(id)
		return
	var near := nearest(p)
	if near:
		desk.new_burn(snappedf(near.epoch_s,0.001))


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or present_pos.is_empty() or not event is InputEventMouse:
		return
	var local := make_input_local(event)
	var p: Vector2 = local.position
	if event is InputEventMouseButton:
		if event.pressed:
			if not Rect2(Vector2.ZERO,size).has_point(p):
				return
			var focus_owner := get_viewport().gui_get_focus_owner()
			if focus_owner is LineEdit:
				focus_owner.release_focus()
			probe = {}
			match event.button_index:
				MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
					dolly(p,1.18 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.18)
					_layout()
				MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE:
					_release()
					if event.double_click:
						frame_all()
						desk.camera_changed()
					else:
						_held = event.button_index
						_start = p
						_moved = false
						if _held==MOUSE_BUTTON_LEFT:
							_pull = _knob(p)
							if _pull:
								_begin = desk.editing[_pull.key]
				_:
					return
		elif _held:
			if not _moved and not _pull and _held==MOUSE_BUTTON_LEFT:
				_click(p)
			_release()
		else:
			return
	elif event is InputEventMouseMotion:
		if not _motion(local,p):
			return
	else:
		return
	get_viewport().set_input_as_handled()

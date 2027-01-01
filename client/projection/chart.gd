extends Control
## Independent trajectory inspector. The vehicle remains under its existing
## pilot's control in both projections, including while a future point is pinned.

signal system_requested()
const System = preload("res://core/astrodynamics/system.gd")
const UI = preload("res://client/program/palette.gd")
const F = preload("res://core/rigid/frame.gd")
const Craft = preload("res://core/rigid/craft.gd")
const Coast = preload("res://core/projection/coast.gd")
const Plot = preload("res://client/projection/plot.gd")
const Legend = preload("res://client/projection/legend.gd")
const PLOT := Rect2(272,105,736,341)
const SCRUB := Rect2(284,507,712,24)
const CLEAR := Rect2(260,40,760,535)
const CENTRE := Vector2(640,275.5)
const Surfaces = preload("res://client/worlds/surfaces.gd")

var primary_name := "Vela"
var _system: Button
var coast: Coast
var traces := []
var zoom := 1.0
var probe := {}
var pinned := false
var end_s := 0.0
var pass_index := 0.0
var markers := {}
var launch := {}
var tracking := false
var powered := false
var metres_per_pixel := 1.0
var _world := ColorRect.new()
var _plot := Plot.new()
var _legend := Legend.new()
var _map := ShaderMaterial.new()
var _ship: Craft
var _others := []
var _revisions := []
var _duration := 0.0
var _pan := Vector2.ZERO
var _spin := Vector2.ZERO
var _origin := [0.0,0.0]
var _x := []
var _y := []
var _z := []
var _scale := 1.0
var _lift := 0.0
var _cursor := Vector2.INF
var _start := Vector2.ZERO
var _drag := MOUSE_BUTTON_NONE
var _scrubbing := false
var _moved := false


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if size.x < 1 or size.y < 1:
		size = Vector2(1280,720)
	_map.shader = preload("res://client/projection/atlas.gdshader")
	_map.set_shader_parameter("weather", Surfaces.texture())
	_world.material = _map
	_plot.chart = self
	_legend.chart = self
	for layer in [_world,_plot,_legend]:
		add_child(layer)
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_system = UI.button(self, "System", Rect2(505, 50, 106, 27), "Open atlas", system_requested.emit, true, 14)
	_system.tooltip_text = "Explore the moving worlds, inspect an encounter or plan a burn"
	_system.visible = system_requested.has_connections()
	_plot.position = PLOT.position
	_plot.size = PLOT.size
	_plot.clip_contents = true
	resized.connect(_resize)
	visibility_changed.connect(_reveal)
	_resize()
	if _ship:
		present(_ship,_others,launch)


func _resize() -> void:
	_world.size = size
	_legend.size = size
	_map.set_shader_parameter("canvas",size)
	_render()


func cancel_drag() -> void:
	_drag = MOUSE_BUTTON_NONE
	_scrubbing = false
	_moved = false


func _reveal() -> void:
	cancel_drag()
	_cursor = Vector2.INF
	if not pinned:
		probe = {}
	if is_visible_in_tree():
		if coast and not pinned and pass_index!=0.0:
			_sample()
			_fit()
		_render()


func camera_name() -> String:
	return "Ground track" if tracking else "Inertial"


func cycle_camera() -> String:
	tracking = not tracking
	frame_all()
	return camera_name()


func frame_all() -> void:
	_pan = Vector2.ZERO
	_spin = Vector2.ZERO
	zoom = 1.0
	_cursor = Vector2.INF
	_drag = MOUSE_BUTTON_NONE
	pinned = false
	probe = {}
	if _duration>0.0:
		_duration = 0.0
		_sample()
	if coast:
		_fit()
	_render()


func present(craft: Craft, others: Array = [], origin: Dictionary = {}) -> void:
	if not craft or craft.state.is_empty():
		return
	# Launch metadata can change independently of the cached trajectory.
	# An empty point means no recorded launch on this body.
	if launch != origin:
		launch = origin.duplicate(true)
		_plot.queue_redraw()
	var change := _ship!=craft
	_ship = craft
	_others = others
	if not is_node_ready():
		return
	_system.visible = system_requested.has_connections()
	var primary := System.primary(craft.state.environment)
	var current := primary.capitalize() if primary else "Local"
	change = change or current != primary_name
	primary_name = current
	_map.set_shader_parameter("world", Surfaces.terrain(primary))
	var all := [craft]
	for other in others:
		if other is Craft and not other.state.is_empty() and other not in all and System.primary(other.state.environment) == primary:
			all.append(other)
	var revisions := []
	for ship in all:
		var s: Dictionary = ship.state
		revisions.append([ship.get_instance_id(),ship.launch_epoch_s(),s.tick,s.hz,s.position_m,s.velocity_mps,
			s.contact_count,s.phase,s.environment,s.thrust_n])
	if revisions==_revisions:
		return
	_revisions = revisions.duplicate(true)
	traces = []
	for ship in all:
		var path := Coast.new()
		if path.read(ship.state, ship.launch_epoch_s()):
			traces.append({"coast":path,"points":[],"screen":[],"lap":0.0})
		elif ship==craft:
			coast = null
			_plot.queue_redraw()
			_legend.queue_redraw()
			return
	if traces.is_empty():
		return
	coast = traces[0].coast
	powered = craft.state.thrust_n>0.0
	if change:
		_duration = 0.0
		probe = {}
	if pinned and not change and probe.time_s > coast.horizon(_duration):
		probe = {}
		pinned = false
	_sample()
	if change:
		frame_all()
	else:
		_fit()
		if pinned:
			probe = coast.at(probe.time_s) if probe.time_s <= end_s else {}
			pinned = not probe.is_empty()
		_render()


# Draw the revolution containing the selected instant. A ten-orbit
# forecast keeps the same visual resolution as a single orbit even for
# a spinning planet. The ruler still addresses the entire forecast.
func _lap(arc: Coast, stop: float) -> float:
	if arc.period_s==null or stop<=arc.period_s or probe.is_empty():
		return 0.0
	return minf(floorf(probe.time_s/arc.period_s),ceilf(stop/arc.period_s)-1.0)


func _sample() -> void:
	end_s = coast.horizon(_duration)
	for i in traces.size():
		var trace: Dictionary = traces[i]
		var arc: Coast = trace.coast
		var horizon := arc.horizon(end_s)
		trace.lap = _lap(arc,horizon)
		if arc.period_s!=null:
			horizon = minf(horizon,(trace.lap+1.0)*arc.period_s)
		trace.points = arc.curve(184 if i==0 else 96,horizon,trace.lap)
	pass_index = traces[0].lap
	markers = {}
	for key in coast.events:
		var event: Dictionary = coast.events[key]
		if pass_index>0.0:
			event = coast.at(event.time_s+pass_index*coast.period_s)
		if not event.is_empty() and event.time_s<=end_s:
			markers[key] = event
			# Put the atmospheric colour change at the physical boundary.
			if key in ["ENTRY","EXIT"]:
				var path: Array = traces[0].points
				var j := path.bsearch_custom(event,func(a,b): return a.time_s < b.time_s)
				if j<path.size() and path[j].time_s!=event.time_s:
					path.insert(j,event)


func _axes() -> void:
	var direction := coast.normal
	var up := [0.0,1.0,0.0] if absf(direction[1]) < 0.99 else [0.0,0.0,1.0]
	_x = F.cross(direction,up)
	_x = F.scale(_x,1.0/F.norm(_x))
	_y = F.cross(_x,direction)
	_z = F.scale(direction,-1.0)
	var yaw := F.spin(F.IDENTITY,_y,_spin.x)
	_x = F.rotate(yaw,_x)
	var roll := F.spin(F.IDENTITY,_x,_spin.y)
	_y = F.rotate(roll,_y)
	_z = F.cross(_x,_y)


func _fit() -> void:
	_axes()
	_lift = 0.0
	var globe := coast.radius_m
	var x0 := INF
	var x1 := -INF
	var y0 := INF
	var y1 := -INF
	var points: Array = traces[0].points
	for row in points:
		var px: float = _unwrap(row.lon_rad,coast.initial.lon_rad) if tracking else F.dot(row.position_m,_x)
		var py: float = row.lat_rad if tracking else F.dot(row.position_m,_y)
		x0 = minf(x0,px)
		x1 = maxf(x1,px)
		y0 = minf(y0,py)
		y1 = maxf(y1,py)
	var width := x1-x0
	var height := y1-y0
	var short := coast.events.has("CONTACT") and maxf(width,height) < (0.6 if tracking else globe*0.60)
	if short and maxf(width,height)>0.0:
		_origin = [0.5*(x0+x1),0.5*(y0+y1)]
		var resolution := globe*1e-8 if not tracking else 1e-8
		_scale = minf(426.0/maxf(width,resolution),249.0/maxf(height,resolution))
	elif tracking:
		_origin = [0.0,0.0]
		# Fit both poles, including the ship and pinned ring. Reserve
		# the lower 25 pixels for the scale at every longitude.
		const BAR := 25.0
		const POLE := 17.0
		_scale = (PLOT.size.y-BAR-2.0*POLE)/PI
		_lift = BAR*0.5
	else:
		x0 = minf(-globe,x0)
		y0 = minf(-globe,y0)
		x1 = maxf(globe,x1)
		y1 = maxf(globe,y1)
		_origin = [0.5*(x0+x1),0.5*(y0+y1)]
		_scale = minf(493.0/(x1-x0),292.0/(y1-y0))


static func _unwrap(angle: float, reference: float) -> float:
	return reference+wrapf(angle-reference,-PI,PI)


func _locate(x: float, y: float) -> Vector2:
	# Scale the global offset with the map to keep wheel zoom anchored.
	var offset := Vector2(x-_origin[0],_origin[1]-y)*(_scale*zoom)
	offset.y -= _lift*zoom
	return CENTRE + _pan + offset


func project(row: Dictionary) -> Vector2:
	if tracking:
		return _locate(_unwrap(row.lon_rad,_origin[0]),row.lat_rad)
	return _locate(F.dot(row.position_m,_x),F.dot(row.position_m,_y))


func hidden_side(row: Dictionary) -> bool:
	if tracking:
		return false
	var p: Array = row.position_m
	var depth := F.dot(p,_z)
	return depth<0.0 and F.dot(p,p)-depth*depth<coast.radius_m*coast.radius_m


func _render() -> void:
	if not coast or not is_node_ready() or not is_visible_in_tree():
		return
	var factor := _scale*zoom
	metres_per_pixel = coast.radius_m/factor if tracking else 1.0/factor
	var rotation := F.spin(F.IDENTITY,coast.angular,-coast.world_s)
	var orient := Basis(F.vector(_x),F.vector(_y),F.vector(_z))
	_map.set_shader_parameter("disk",_locate(0,0))
	_map.set_shader_parameter("centre_lon",_origin[0] if tracking else 0.0)
	_map.set_shader_parameter("air_height_m",coast.ATMOSPHERE_M)
	_map.set_shader_parameter("pixels",factor if tracking else factor*coast.radius_m)
	_map.set_shader_parameter("radius_m",coast.radius_m)
	_map.set_shader_parameter("to_fixed",F.basis(rotation)*orient)
	var body := System.primary(_ship.state.environment)
	_map.set_shader_parameter("sun", F.basis(rotation) * Surfaces.light(body, coast.world_s))
	_map.set_shader_parameter("tracking",tracking)
	_map.set_shader_parameter("atmosphere",coast.atmosphere)
	_map.set_shader_parameter("solid",coast.solid)
	for trace in traces:
		var screen := PackedVector2Array()
		for row in trace.points:
			screen.append(project(row))
		trace.screen = screen
	if not pinned:
		_hover(_cursor)
	_plot.queue_redraw()
	_legend.queue_redraw()


func seam(a: Vector2, b: Vector2) -> bool:
	return tracking and absf(a.x-b.x) > PI*_scale*zoom


func _hover(at: Vector2) -> void:
	probe = {}
	if SCRUB.has_point(at) and end_s>0.0:
		probe = coast.at(end_s * clampf((at.x-SCRUB.position.x)/SCRUB.size.x,0,1))
		return
	if not PLOT.has_point(at):
		return
	var path: Array = traces[0].points
	var screen: PackedVector2Array = traces[0].screen
	var closest := 15.0
	var eta := -1.0
	for i in range(1,screen.size()):
		var first := screen[i-1]
		var last := screen[i]
		if seam(first,last):
			var offset := signf(first.x-last.x)*TAU*_scale*zoom
			if at.distance_squared_to(first)<at.distance_squared_to(last):
				last.x += offset
			else:
				first.x -= offset
		var d := last-first
		if d.is_zero_approx():
			continue
		var u := clampf((at-first).dot(d)/d.length_squared(),0.0,1.0)
		var dist := at.distance_to(first+d*u)
		if dist < closest:
			closest = dist
			eta = lerpf(path[i-1].time_s,path[i].time_s,u)
	if eta >= 0.0:
		probe = coast.at(eta)


func _sample_cursor(p: Vector2) -> void:
	_cursor = p
	_hover(p)
	for trace in traces:
		if trace.lap!=_lap(trace.coast,trace.coast.horizon(end_s)):
			_sample()
			_fit()
			_render()
			return
	_plot.queue_redraw()
	_legend.queue_redraw()


func _wheel(mouse: InputEventMouseButton, p: Vector2) -> void:
	var factor := 1.21 if mouse.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0/1.21
	if mouse.shift_pressed:
		if end_s>0.0 and is_finite(end_s*factor):
			_duration = end_s*factor
			pinned = false
			probe = {}
			_cursor = Vector2.INF
			_sample()
			_fit()
	elif is_finite(zoom*factor) and zoom*factor>0.0:
		var offset := p-CENTRE-_pan
		var shifted := _pan + offset*(1.0-factor)
		if not shifted.is_finite() or not Vector2(_scale*coast.radius_m*zoom*factor,0.0).is_finite():
			return
		_pan = shifted
		zoom *= factor
	_render()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not coast or not event is InputEventMouse:
		return
	var p: Vector2 = make_input_local(event).position
	var plot := PLOT.has_point(p)
	var strip := SCRUB.has_point(p)
	if event is InputEventMouseButton:
		if event.pressed:
			if not plot and not strip:
				return
			match event.button_index:
				MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN:
					_wheel(event,p)
				MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT:
					if event.double_click:
						frame_all()
					else:
						_start = p
						_drag = event.button_index
						_moved = false
						_scrubbing = strip
						if strip:
							_sample_cursor(p)
							pinned = not probe.is_empty()
				_:
					return
		elif _drag != MOUSE_BUTTON_NONE:
			if not _moved and not _scrubbing and _drag == MOUSE_BUTTON_LEFT:
				_sample_cursor(p)
				pinned = not probe.is_empty()
			_drag = MOUSE_BUTTON_NONE
		else:
			return
	elif event is InputEventMouseMotion:
		if _drag == MOUSE_BUTTON_NONE:
			if not pinned and (_cursor!=Vector2.INF or plot or strip):
				_sample_cursor(p if plot or strip else Vector2.INF)
			return
		_moved = _moved or _start.distance_to(p)>3
		if _scrubbing:
			_sample_cursor(Vector2(clampf(p.x,SCRUB.position.x,SCRUB.end.x-0.001),SCRUB.position.y+8.0))
			pinned = not probe.is_empty()
		elif _moved:
			if not tracking and _drag==MOUSE_BUTTON_RIGHT:
				_spin += event.relative*0.008
				_axes()
			else:
				_pan += event.relative
			_render()
	else:
		return
	get_viewport().set_input_as_handled()

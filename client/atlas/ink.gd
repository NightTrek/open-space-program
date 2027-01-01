extends Control
## Depth-aware traces and a collision-aware label layer. Every marker
## remains selectable from the event ruler even when text would overlap.
const UI = preload("res://client/program/palette.gd")
const Titles = preload("res://client/projection/legend.gd")
const System = preload("res://core/astrodynamics/system.gd")
const F = System.F
const DIAMOND := 5.0
const PLAN := Color("ffbf72")
const PEER := Color("c599ff")
const BLUE := Color("79c9ff")
const MAP := Color("89a9c5")
const SHADOW := Color("04111ee8")
const CAPTIONS := {"AP": "Apoapsis", "PE": "Periapsis", "AN": "Ascending", "DN": "Descending",
	"BURN": "Burn", "CUTOFF": "Cutoff", "ESCAPE": "Escape", "ENCOUNTER": "Encounter", "CLOSEST": "Closest",
	"ENTRY": "Air entry", "EXIT": "Air exit", "CONTACT": "Impact"}
var plot
var _labels := []
var _hits := []
var _leaders := []
var _symbols := []
var _mark_pixels := PackedVector2Array()
var _requests: Array[Dictionary] = []
var _paint_order: Array[Callable] = []
var _keep_clear := []
var _route := PackedVector2Array()
var _overview := false
var _distant := false
var _pointer := Vector2.INF


func _ready() -> void:
	plot.gui_input.connect(_track_pointer)
	plot.mouse_exited.connect(func(): _pointer = Vector2.INF)


# Use the same plot-local position as the preview and release handlers.
func _track_pointer(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_pointer = event.position
	elif event is InputEventMouseButton:
		_pointer = event.position if event.button_index == MOUSE_BUTTON_LEFT and not plot._moved else Vector2.INF


func pick(at: Vector2, include_disks := true) -> Variant:
	var key: Variant = label_at(at, _hits)
	if key != null or not include_disks:
		return key
	return disk_at(at, _hits)


func label_at(at: Vector2, hits: Array) -> Variant:
	for hit in hits:
		if hit.rect.has_point(at):
			return hit.key
	return null


func disk_at(at: Vector2, names: Array, awaiting_draw := false) -> Variant:
	for i in range(plot.bodies.size() - 1, -1, -1):
		var body: Dictionary = plot.bodies[i]
		if not _disk_hit(at, body):
			continue
		# A refit can put a moon and its named parent on one dot.
		# Ignore a moon label from before Fit. If neither name is
		# visible, keep the same depth order as the drawn view.
		var world: Dictionary = System.BODIES[body.id]
		if _compact_satellite(world, plot.atlas.selects_body(body.id)) \
				and _named(world.parent, names) and (awaiting_draw or not _named(body.id, names)) \
				and plot.bodies.any(func(other): return other.id == world.parent and _disk_hit(at, other)):
			continue
		return body.id
	return null


func _disk_hit(at: Vector2, body: Dictionary) -> bool:
	return at.distance_to(body.at) <= maxf(10.0, body.radius - 6.0)


func _named(id: String, hits: Array) -> bool:
	return hits.any(func(hit): return hit.key is String and hit.key == id)


func _compact_satellite(world: Dictionary, selected: bool) -> bool:
	return _stellar_view() and not selected and world.parent and world.parent != plot.atlas.focus_id \
		and world.orbit_m * plot.scale_px < 20.0


func _inside(p: Vector2, edge := 0.0) -> bool:
	return Rect2(Vector2.ZERO, size).grow(-edge).has_point(p)


func _text(at: Vector2, copy: String, tint: Color, px := 13) -> void:
	draw_string(ThemeDB.fallback_font, at, copy, HORIZONTAL_ALIGNMENT_LEFT, -1, px, tint)


func _over_plan(box: Rect2) -> bool:
	for point in _route:
		if box.has_point(point):
			return true
	return false


func _crosses(a: Vector2, b: Vector2, box: Rect2) -> bool:
	# Test the box axes first, then the normal to the segment.
	if not Rect2(a, Vector2.ZERO).expand(b).intersects(box, true):
		return false
	var normal := (b - a).orthogonal()
	return absf(normal.dot(box.get_center() - a)) <= normal.abs().dot(box.size) * 0.5


# The last chance to name a scheduled destination can put the box
# between widely spaced samples or across a different flight's coast.
func _over_track(box: Rect2) -> bool:
	for path in plot.atlas.rows:
		var points: Array = path.points
		if points.size() < 2:
			continue
		var previous: Vector2 = plot.project(points[0].position_m)
		for i in range(1, points.size()):
			var next: Vector2 = plot.project(points[i].position_m)
			if _crosses(previous, next, box):
				return true
			previous = next
	return false


func _clear_leader(p: Vector2, anchor: Vector2, box: Rect2) -> bool:
	for other in _labels:
		if _crosses(p, anchor, other.grow(2)):
			return false
	for link in _leaders:
		if _crosses(link[0], link[1], box.grow(2)) \
				or Geometry2D.segment_intersects_segment(p, anchor, link[0], link[1]) != null:
			return false
	for symbol in _symbols:
		var center: Vector2 = symbol[0]
		var radius: float = symbol[1]
		var closest := Geometry2D.get_closest_point_to_segment(center, p, anchor)
		if box.grow(radius).has_point(center) or closest.distance_to(center) < radius:
			return false
	return true


# Local marks can share a point. Keep the line out of captions and markers
# on either side of the draw order. Prefer a clear line, then a centred
# origin within each group. A blocked route is never a fallback.
func _local_cost(p: Vector2, start: Vector2, anchor: Vector2, box: Rect2) -> int:
	for symbol: Array in _symbols:
		var center: Vector2 = symbol[0]
		var radius: float = symbol[1]
		if center.distance_to(center.clamp(box.position, box.end)) <= radius:
			return -1
		if p.distance_to(center) > radius:
			var closest := Geometry2D.get_closest_point_to_segment(center, start, anchor)
			if closest.distance_to(center) <= radius:
				return -1
	for other: Rect2 in _labels:
		var padded := other.grow(2)
		if not padded.has_point(p) and _crosses(start, anchor, padded):
			return -1
	var crossed := false
	for link: Array in _leaders:
		if _crosses(link[0], link[1], box.grow(2)):
			return -1
		if start != link[0] and Geometry2D.segment_intersects_segment(start, anchor, link[0], link[1]) != null:
			crossed = true
	return 2 * int(crossed) + int(start != p)


# Local captions reserve space before painting. Keep the original order
# of glyphs, leaders and hit regions even when the reservation order changes.
func _paint(action: Callable) -> void:
	if _overview:
		action.call()
	else:
		_paint_order.append(action)


func _reserve(slot: Dictionary) -> void:
	_labels.append(slot.box)
	_leaders.append([slot.start, slot.anchor])


func _layout(order: Array, fixed: Dictionary = {}) -> Dictionary:
	var reserved := _labels.size()
	var leaders := _leaders.size()
	for i: int in fixed:
		if i not in order:
			_reserve(fixed[i])
	var slots := {}
	var retry := []
	for i: int in order:
		var request := _requests[i]
		var slot := _place(request.point, request.width, request.key, request.reach, false)
		if slot:
			slots[i] = slot
			_reserve(slot)
		if not slot or slot.crossed:
			retry.append(i)
	_labels.resize(reserved)
	_leaders.resize(leaders)
	return {"slots": slots, "retry": retry}


# Only the non-interactive NOW caption can move after the final layout.
# If its leader still crosses another, keep every clickable slot fixed.
func _repair_now(slots: Dictionary) -> void:
	if not slots.has(0) or _requests[0].key != null:
		return
	var now: Dictionary = slots[0]
	for other: Dictionary in slots.values():
		if other.crossed and other.start != now.start and Geometry2D.segment_intersects_segment(
				other.start, other.anchor, now.start, now.anchor) != null:
			var trial := _layout([0], slots)
			if trial.retry.is_empty():
				slots[0] = trial.slots[0]
			return


# A hover can move a world before the click is released. Keep the
# painted caption under the pointer while its own marker stays put.
func _hovered_caption() -> Dictionary:
	if _overview or plot.atlas.pinned or get_viewport().gui_get_hovered_control() != plot:
		return {}
	var pointer := _pointer
	if plot._pressed:
		if plot._pressed != MOUSE_BUTTON_LEFT or plot._moved:
			return {}
		pointer = plot._start
	for hit in _hits:
		if hit.rect.has_point(pointer):
			return hit if hit.has("slot") else {}
	return {}


func _paint_local(held: Dictionary) -> void:
	var order := range(_requests.size())
	var fixed := {}
	if held:
		for i in _requests.size():
			var request := _requests[i]
			if is_same(request.key, held.key) and request.point == held.slot.point and request.width == held.rect.size.x:
				fixed[i] = held.slot
				order.erase(i)
				break
	var plan := _layout(order, fixed)
	if plan.retry:
		# Keep NOW first for crossed leaders. A missing caption may
		# need its space, so try that caption first and keep all labels.
		var priority: Array = plan.retry.duplicate()
		if _requests[0].key == null and priority.front() != 0 and plan.slots.has_all(priority):
			priority.push_front(0)
		var reordered: Array = priority + order.filter(func(i): return i not in priority)
		if reordered != order:
			var trial := _layout(reordered, fixed)
			if trial.slots.has_all(plan.slots.keys()) and (trial.slots.size() > plan.slots.size() \
					or trial.retry.size() < plan.retry.size()):
				plan = trial
	plan.slots.merge(fixed)
	if plan.retry:
		_repair_now(plan.slots)
	for i: int in plan.slots:
		_requests[i].slot = plan.slots[i]
	for action: Callable in _paint_order:
		action.call()
	_requests.clear()
	_paint_order.clear()


func _caption(slot: Dictionary, title: String, tint: Color, key: Variant) -> bool:
	if not slot:
		return false
	var box: Rect2 = slot.box
	draw_line(slot.start, slot.anchor, Color(tint, 0.65), 1.0, true)
	draw_style_box(UI.box(SHADOW, 5, Color(tint, 0.35)), box)
	_text(box.position + Vector2(8, 16), title, tint)
	_reserve(slot)
	if key != null:
		var hit := {"key": key, "rect": box}
		if not _overview:
			hit.slot = slot
		_hits.append(hit)
	return true


func _badge(p: Vector2, title: String, tint: Color, key: Variant = null, reach := 15.0, extend := false) -> bool:
	var width := ThemeDB.fallback_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 17
	if _overview:
		return _caption(_place(p, width, key, reach, extend), title, tint, key)
	var request := {"point": p, "width": width, "key": key, "reach": reach, "slot": {}}
	_requests.append(request)
	_paint_order.append(func(): _caption(request.slot, title, tint, key))
	return true


func _place(p: Vector2, width: float, key: Variant, reach: float, extend: bool) -> Dictionary:
	var center: Vector2 = plot.project(F.ZERO) if _overview else size * 0.5
	var right := 1.0 if p.x >= center.x else -1.0
	var side := 1.0 if _overview and p.y > center.y else -1.0
	var lifts := [27.0, -27.0, 0.0, 55.0, -55.0]
	if extend:
		reach += width
		lifts = [55.0, -55.0, 27.0, -27.0, 0.0]
	var attempts := [[right, reach, lifts], [-right, reach, lifts]]
	var starts := [p]
	# A nearby flight can block two rows of a schedule at once.
	# Exhaust both sides at each distance before lengthening the lines.
	var outer := []
	if not _overview:
		outer = [83.0]
	elif key is Dictionary and _numbered(key, plot.atlas.prediction().burns.size()):
		outer = [83.0, 111.0, 139.0]
	for offset: float in outer:
		for direction in [right, -right]:
			attempts.append([direction, reach, [offset, -offset]])
	if not _overview:
		for direction in [right, -right]:
			attempts.append([direction, reach + width, [55.0, -55.0, 27.0, -27.0, 0.0]])
		# Near the viewport edge a neighbouring marker can block every
		# line from the centre. Also try the edges of the peer square.
		if key is int:
			starts.append_array([p + Vector2.UP * 5.0, p + Vector2.DOWN * 5.0])
	var best := 4
	var fallback := {}
	for attempt: Array in attempts:
		var direction: float = attempt[0]
		for lift: float in attempt[2]:
			var anchor := p + Vector2(direction * attempt[1], side * lift)
			var box := Rect2(anchor - Vector2(width if direction < 0 else 0, 11.5), Vector2(width, 23.0))
			if not Rect2(Vector2.ZERO, size).grow(-6).encloses(box):
				continue
			if _labels.any(func(rect): return rect.grow(3).intersects(box)):
				continue
			if _overview:
				if _keep_clear.any(func(point): return box.grow(10).has_point(point)) or _over_plan(box.grow(4)):
					continue
				if absf(lift) in outer:
					# Ignore crossings inside the burn diamond itself.
					var edge := p.move_toward(anchor, DIAMOND)
					if _local_cost(p, edge, anchor, box) not in [0, 1]:
						continue
				if extend:
					# A nearby ship can block the middle of a schedule label.
					# Meet the nearer edge inside its rounded corners.
					if not plot.atlas.solution:
						anchor.y = clampf(p.y, box.position.y + 5.0, box.end.y - 5.0)
					if not _clear_leader(p, anchor, box):
						continue
					if not plot.atlas.solution and _over_track(box.grow(2)):
						continue
				return {"start": p, "anchor": anchor, "box": box}
			for start: Vector2 in starts:
				var cost := _local_cost(p, start, anchor, box)
				if cost >= 0 and cost < best:
					best = cost
					fallback = {"point": p, "start": start, "anchor": anchor, "box": box, "crossed": cost >= 2}
					if cost == 0:
						return fallback
	return fallback


func _arrow(at: Vector2, dir: Vector2, tint: Color, radius: float) -> void:
	if dir.length_squared() == 0:
		dir = Vector2.UP
	var side := dir.orthogonal()
	var points := PackedVector2Array([at + dir * radius * 1.44, at + (-dir + side) * radius,
		at - dir * radius * 0.40, at - (dir + side) * radius])
	draw_colored_polygon(points, tint)
	points.append(points[0])
	draw_polyline(points, UI.DARK, 1.35, true)


func _ring(at: Vector2, radius: float, color: Color) -> void:
	if radius < 5.0 or absf(at.distance_to(size * 0.5) - radius) > size.length() * 0.5:
		return
	draw_arc(at, radius, 0.0, TAU, 150, color, 1.15, true)


func _worlds() -> void:
	var active = plot.atlas
	for body in plot.bodies:
		var b: Dictionary = System.BODIES[body.id]
		var selected: bool = active.selects_body(body.id)
		var point: Vector2 = body.at
		var tint := PLAN if selected else BLUE
		if b.parent == active.focus_id:
			var r: float = b.orbit_m * plot.scale_px
			var center: Vector2 = plot.project(F.ZERO)
			if r >= 6.0 and r < 4.0 * (size.length() + center.length()):
				var points := PackedVector2Array()
				for i in 241:
					var f := TAU * i / 240.0
					points.append(plot.project([0.0, b.orbit_m * cos(f), -b.orbit_m * sin(f)]))
				draw_polyline(points, Color(tint, 0.41 if selected else 0.22), 1.25, true)
		if b.parent and selected:
			_ring(point, System.sphere(body.id) * plot.scale_px, Color(PLAN, 0.50))
		var air: float = active.atmosphere_m(body.id)
		if air > 0.0 and body.radius > 15.0:
			_ring(point, body.radius + air * plot.scale_px, Color(BLUE, 0.43))
		if not _inside(point, 11):
			continue
		if body.radius < 4.0:
			draw_circle(point, 6.0, Color(tint, 0.19), true, -1.0, true)
			draw_circle(point, 3.4, tint, true, -1.0, true)
		if selected:
			var radius := maxf(9.0, body.radius + 5.0)
			for i in 4:
				draw_arc(point, radius, i * PI * 0.5 - 0.28, i * PI * 0.5 + 0.28, 14, PLAN, 1.8, true)


# At stellar distances a parking orbit fits inside its marker. Leave its
# events on the ruler and in Inspect event. Show the selected epoch here
# too, with command names taking priority at a shared periapsis.
func _stellar_view() -> bool:
	var active = plot.atlas
	return active.focus_id == active.destinations.root_id and \
		System.BODIES[active.focus_id].radius_m * plot.scale_px < 16.0


func _overview_mark(mark: Dictionary, forecast) -> bool:
	return mark.kind in ["BURN", "CONTACT", "ENTRY", "EXIT"] or _highlight(mark, forecast)


func mark_pixel(forecast, index: int) -> Vector2:
	if forecast is Dictionary:
		return forecast.pixels[index]
	return plot.project(forecast.marks[index].position_m)


# A hidden encounter can be nearer than the burn by a fraction of a
# pixel. Apply the same diamond priority to the last draw and live view.
func diamond_index(at: Vector2, forecast) -> int:
	var overview: bool = forecast.overview if forecast is Dictionary else _stellar_view()
	if not overview:
		return -1
	var best := INF
	var found := -1
	for i in forecast.marks.size():
		var mark: Dictionary = forecast.marks[i]
		if not _overview_mark(mark, forecast):
			continue
		var center := mark_pixel(forecast, i)
		var offset := (at - center).abs()
		if offset.x + offset.y > DIAMOND or not _inside(center, 8.0):
			continue
		var distance := offset.length_squared()
		if distance < best or (distance == best and _highlight(mark, forecast)):
			best = distance
			found = i
	return found


func diamond_time(at: Vector2) -> float:
	var i := diamond_index(at, plot.atlas)
	return plot.atlas.marks[i].time_s if i >= 0 else -1.0


func _overview_layout() -> void:
	_leaders.clear()
	_symbols.clear()
	_keep_clear.clear()
	_route.clear()
	var active = plot.atlas
	_overview = _stellar_view()
	_distant = false
	if not _overview:
		return
	var extent := 0.0
	for body in plot.bodies:
		_keep_clear.append(body.at)
		extent = maxf(extent, System.BODIES[body.id].orbit_m * plot.scale_px)
	_distant = extent < 64.0
	if active.plots_ship():
		var row: Dictionary = active.coast.at(0.0, active.focus_id)
		if row:
			_keep_clear.append(plot.project(row.position_m))
	for mark in active.marks:
		if mark.kind == "BURN" or _highlight(mark, active):
			_keep_clear.append(plot.project(mark.position_m))


func _highlight(mark: Dictionary, active) -> bool:
	if not active.pinned or mark.time_s != active.cursor_s:
		return false
	return mark.kind == "BURN" or not active.marks.any(
		func(other): return other.kind == "BURN" and other.time_s == mark.time_s)


func _world_labels() -> void:
	var missing := {}
	for body in plot.bodies:
		if not _overview and _inside(body.at):
			_symbols.append([body.at, 10.0])
		if not _inside(body.at, 5):
			continue
		var selected: bool = plot.atlas.selects_body(body.id)
		var world: Dictionary = System.BODIES[body.id]
		if _distant and not world.parent and not selected:
			continue
		if _compact_satellite(world, selected):
			continue
		var tint := PLAN if selected else MAP
		if body.radius < 105.0:
			var placed := _badge(body.at, body.id.capitalize(), tint, body.id, maxf(19.0, body.radius + 10.0))
			if not placed and selected and _overview and not _distant \
					and (plot.atlas.solution or plot.atlas.proposed.burns):
				missing = body
	# Try one badge width farther out only after all the usual positions
	# and hit targets have been reserved.
	if missing:
		for body in plot.bodies:
			if body.id != missing.id:
				_symbols.append([body.at, maxf(10.0, body.radius)])
		_badge(missing.at, missing.id.capitalize(), PLAN, missing.id, maxf(19.0, missing.radius + 10.0), true)


func _segment(a: Vector2, b: Vector2, tint: Color, width: float) -> void:
	if not a.is_finite() or not b.is_finite() or a.distance_squared_to(b) < 0.0001:
		return
	if not _inside(a) and not _inside(b) and not Rect2(a, Vector2.ZERO).expand(b).grow(2.0).intersects(Rect2(Vector2.ZERO, size)):
		return
	if width > 1.9:
		draw_line(a, b, Color("020912ac"), width + 2.7, true)
	draw_line(a, b, tint, width, true)


func _path(path: Dictionary) -> void:
	var points: Array = path.points
	if points.size() < 2:
		return
	var plan: bool = path.role == "plan"
	var peer: bool = path.role == "peer"
	var main: bool = plan or (not peer and not plot.atlas.proposed.legs)
	var base := PLAN if plan else (PEER if peer else UI.SEA)
	if peer and plot.atlas.target_index != path.index:
		base.a = 0.54
	var width := 2.45 if main else 1.6
	var at: Vector2 = plot.project(points[0].position_m)
	var distance := 0.0
	if _overview and plan:
		_route.append(at)
	for i in range(1, points.size()):
		var point: Dictionary = points[i]
		var next: Vector2 = plot.project(point.position_m)
		if _overview and plan and next.distance_squared_to(_route[-1]) >= 4.0:
			_route.append(next)
		var behind: bool = plot.hidden(point.position_m, next)
		var tint := Color(base, 0.47) if behind else base
		var air: float = plot.atlas.atmosphere_m(point.primary) if not peer and not plan else 0.0
		if air > 0.0 and point.altitude_m < air:
			tint = UI.RED
		if not (behind and i % 2 == 0) and not (peer and i % 4 == 0) and not (plan and i % 6 == 0):
			_segment(at, next, tint, width)
		if main and not behind and _inside(next, 12):
			distance += at.distance_to(next)
			if distance > 147.0 and next.distance_to(at) > 0.1:
				_arrow(next, (next - at).normalized(), tint, 5.0)
				distance = 0.0
		at = next


func _trail() -> void:
	var active = plot.atlas
	if not active.plots_ship():
		return
	var a := Vector2.INF
	for row in active.trail:
		var data: Dictionary = row if active.primary == active.focus_id else System.convert(
			row.position_m, F.ZERO, active.primary, active.focus_id, row.epoch_s)
		if data:
			var b: Vector2 = plot.project(data.position_m)
			if a != Vector2.INF:
				_segment(a, b, Color("bed5e696"), 1.65)
			a = b


func _ships() -> void:
	var active: Variant = plot.atlas
	var row: Dictionary = active.coast.at(0.0, active.focus_id) if active.plots_ship() else {}
	if row:
		var at: Vector2 = plot.project(row.position_m)
		if _inside(at, 10.0):
			_symbols.append([at, 14.0])
			var dir := Vector2(F.dot(row.velocity_mps, plot.x_axis), -F.dot(row.velocity_mps, plot.y_axis)).normalized()
			_paint(func():
				draw_circle(at, 14, Color("78f3cd40"), true, -1.0, true)
				_arrow(at, dir, UI.TEXT, 9.0)
			)
			_badge(at, str(active.ship.state.name).left(21) + "   ·   NOW", UI.TEXT, null, 25.0)
	var peers := []
	for i: int in active.peer_paths.size():
		if not active.plots_peer(i):
			continue
		var other: Dictionary = active.peer_paths[i].at(0.0, active.focus_id)
		if not other:
			continue
		var p: Vector2 = plot.project(other.position_m)
		if not _inside(p, 9.0):
			continue
		if _overview:
			peers.append(p)
		# A 12 px radius encloses the peer's 16 px square hit target.
		_symbols.append([p, 8.0 if _overview else 12.0])
		_paint(func():
			draw_rect(Rect2(p - Vector2(5, 5), Vector2(10, 10)), SHADOW)
			draw_rect(Rect2(p - Vector2(5, 5), Vector2(10, 10)), PEER, false, 1.8)
		)
		_badge(p, "%02d   %s" % [active.flight_number(i), str(active.peers[i].state.name).left(16)], PEER, i)
		_paint(func(): _hits.append({"rect": Rect2(p - Vector2(8, 8), Vector2(16, 16)), "key": i}))
	# Reserve peer squares for burns and worlds after placing all flight names.
	_keep_clear.append_array(peers)


func _cursor_position() -> Vector2:
	var active: Variant = plot.atlas
	if active.cursor_s > 0.0 and active.plots_ship():
		var probe: Dictionary = active.prediction().at(active.cursor_s, active.focus_id)
		if probe:
			var p: Vector2 = plot.project(probe.position_m)
			if _inside(p):
				if not _overview and active.pinned:
					_symbols.append([p, 9.0])
				return p
	return Vector2.INF


static func _numbered(mark: Dictionary, burn_count: int) -> bool:
	return mark.has("burn_index") and not mark.has("title") and burn_count > 1


# Number only the burns in the current forecast. The view can hide
# diamonds and the queue can still contain burns beyond this span.
static func event_caption(mark: Dictionary, burn_count: int) -> String:
	var title: String = mark.get("title", CAPTIONS.get(mark.kind, mark.kind))
	if _numbered(mark, burn_count):
		title += " %d" % (mark.burn_index + 1)
	return title


func _marks() -> void:
	_mark_pixels = PackedVector2Array()
	var burn_count: int = plot.atlas.prediction().burns.size()
	for mark: Dictionary in plot.atlas.marks:
		var p: Vector2 = plot.project(mark.position_m)
		_mark_pixels.append(p)
		if not _inside(p, 8.0) or (_overview and not _overview_mark(mark, plot.atlas)):
			continue
		var burn: bool = mark.kind == "BURN"
		_symbols.append([p, DIAMOND + 1.0 if _overview else DIAMOND])
		var selected: bool = _overview and _highlight(mark, plot.atlas)
		var title := event_caption(mark, burn_count)
		var tint := BLUE
		if mark.kind in ["AN", "DN"]:
			tint = PEER
		elif mark.kind in ["ESCAPE", "ENCOUNTER", "BURN", "CLOSEST"]:
			tint = PLAN
		elif mark.kind in ["CONTACT", "ENTRY", "EXIT"]:
			tint = UI.RED
		if mark.kind in ["AP", "PE"]:
			title = "%s   %s" % [mark.kind, Titles.distance(mark.altitude_m, false)]
		elif mark.get("destination", ""):
			title = "%s   %s" % [title, mark.destination.capitalize()]
		var vertices := PackedVector2Array([p + Vector2.UP * DIAMOND, p + Vector2.RIGHT * DIAMOND,
			p + Vector2.DOWN * DIAMOND, p + Vector2.LEFT * DIAMOND, p + Vector2.UP * DIAMOND])
		_paint(func():
			draw_colored_polygon(vertices.slice(0, 4), SHADOW)
			draw_polyline(vertices, tint, 1.7, true)
		)
		if not (_distant and burn) or selected:
			_badge(p, title, tint, mark, 26.0)


func _cursor(cursor: Vector2) -> void:
	if cursor.is_finite():
		if _overview:
			_symbols.append([cursor, 10.0])
		draw_circle(cursor, 9.0, SHADOW)
		draw_arc(cursor, 7.6, 0.0, TAU, 24, PLAN, 2.25, true)
		draw_circle(cursor, 3.2, PLAN, true, -1.0, true)


func _reference() -> void:
	var active = plot.atlas
	_text(Vector2(17, 26), active.frame_label(), UI.TEXT, 16)
	var p := Vector2(17, size.y - 20)
	var unit := pow(10.0, floorf(log(94.0 / plot.scale_px) / log(10.0)))
	var span := unit
	for mul in [2, 5]:
		if unit * mul * plot.scale_px <= 94.0:
			span = unit * mul
	var right := p + Vector2(span * plot.scale_px, 0.0)
	draw_polyline(PackedVector2Array([p + Vector2.UP * 5, p, right, right + Vector2.UP * 5]), MAP, 1.65, true)
	var caption := String.num(span / 1.0e9, 0) + " Gm" if span >= 1.0e9 and span < 1.0e13 else Titles.distance(span, false)
	_text(right + Vector2(8, 4), caption, UI.SUB)
	var origin := Vector2(size.x - 45, 50)
	for item in [[[-1, 0, 0], "N", PEER], [[0, 1, 0], "0°", UI.SEA], [[0, 0, -1], "E", BLUE]]:
		var v := Vector2(F.dot(item[0], plot.x_axis), -F.dot(item[0], plot.y_axis))
		draw_line(origin, origin + v * 24, item[2], 1.5, true)
		_text(origin + v * 33 + Vector2(-4, 4), item[1], item[2], 11)
	draw_circle(origin, 2.5, UI.TEXT)
	var x := size.x - 20
	for role in ["peer", "plan", "coast"]:
		var label := ""
		if role == "plan":
			label = plot.burn_label
		elif active.rows.any(func(path): return path.role == role):
			label = "Flights" if role == "peer" else "Coast"
		if label.is_empty():
			continue
		var tint := UI.SEA if role == "coast" else (PLAN if role == "plan" else PEER)
		x -= 55
		_text(Vector2(x, p.y + 4), label, tint)
		draw_line(Vector2(x - 24, p.y), Vector2(x - 6, p.y), tint, 2.0, true)
		x -= 40


func _draw() -> void:
	if not plot or not plot.atlas.ship or plot.x_axis.is_empty():
		return
	var held := _hovered_caption()
	_labels = [Rect2(0, 0, 211, 38), Rect2(size.x - 88, 0, 88, 98), Rect2(0, size.y - 39, size.x, 40)]
	# A pending click may still refer to the preceding draw.
	_hits = []
	_overview_layout()
	_worlds()
	_trail()
	for path in plot.atlas.rows:
		_path(path)
	var cursor: Vector2 = _cursor_position()
	# A moving preview must not relocate or obscure a clickable caption.
	var preview: bool = not _overview and not plot.atlas.pinned
	if preview:
		_cursor(cursor)
	_ships()
	_marks()
	if not preview:
		_paint(_cursor.bind(cursor))
	# Only moving worlds may pass behind a held caption. Check the
	# current ships and event diamonds before adding world clearances.
	if held:
		var slot: Dictionary = held.slot
		if _local_cost(slot.point, slot.start, slot.anchor, slot.box) < 0:
			held = {}
	_world_labels()
	if not _overview:
		_paint_local(held)
	_reference()
	draw_rect(Rect2(Vector2.ZERO, size), UI.EDGE, false, 1.4)
	# Store the hit boxes from this layout after their paint pass.
	plot._remember_labels()

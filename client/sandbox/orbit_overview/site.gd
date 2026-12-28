extends RefCounted
## Keep the action near the chosen time while preserving all chart hits.
## A crowded, off-screen or moving selection falls back to a fixed dock.
const DOCK := Rect2(534, 662, 169, 38)
const FACE := Vector2(122, 38)


static func locate(chart, events, key: String) -> Rect2:
	var point: Vector2 = events._project(chart.probe)
	var bounds := Rect2(Vector2.ZERO, events.size).grow(-12)
	if not bounds.has_point(point):
		return DOCK
	var anchor := Rect2(point, Vector2.ZERO).grow(24)
	if key:
		var mark: Button = events.get_node(key)
		if not mark.visible or mark.outside:
			return DOCK
		anchor = mark.get_rect()
	var half := (anchor.size + FACE) / 2 + Vector2(10, 10)
	var h := Vector2.RIGHT * half.x * (-1 if point.x < bounds.get_center().x else 1)
	var v := Vector2.DOWN * half.y * (-1 if anchor.get_center().y < point.y else 1)
	for step in [h, v, -h, -v]:
		var rect := Rect2((anchor.get_center() + step - FACE / 2).round(), FACE)
		if bounds.encloses(rect) and _clear(rect, point, events, chart):
			return Rect2(rect.position + events.position, FACE)
	return DOCK


static func allows_reading(rect: Rect2, chart, events) -> bool:
	var point: Vector2 = events._project(chart.probe) if chart.pinned and chart.probe else Vector2.INF
	return _clear(rect, point, events, chart)


static func _clear(rect: Rect2, point: Vector2, events, chart) -> bool:
	# The scale, flight notifications and Watch strip may appear while
	# stationary. Reserve their footprints so an action never jumps on hover.
	if rect.intersects(Rect2(0, events.size.y - 54, 300, 54)) or rect.intersects(Rect2(332, 0, 616, 90)):
		return false
	if rect.grow(22).has_point(point) or rect.grow(32).has_point(events._project(chart.coast.initial)):
		return false
	for mark in events.get_children():
		if mark.visible and (rect.grow(7).intersects(mark.get_rect()) or rect.grow(20).has_point(mark.point)):
			return false
	# Compare in chart coordinates, covering the full 15-pixel hit radius
	# and both ends of a ground track that crosses the date line.
	var scale: float = events.size.x / chart.PLOT.size.x
	var room := Rect2(chart.PLOT.position + rect.position / scale, rect.size / scale).grow(16)
	# Keep the visible launch square or pad corners clear of the panel.
	if chart.tracking and room.has_point(chart._plot._launch_position()):
		return false
	for trace in chart.traces:
		var path: PackedVector2Array = trace.screen
		for i in range(1, path.size()):
			var a := path[i - 1]
			var b := path[i]
			if chart.seam(a, b):
				var shift: Vector2 = Vector2.RIGHT * signf(a.x - b.x) * TAU * chart._scale * chart.zoom
				if room.intersects(Rect2(a, b + shift - a).abs(), true):
					return false
				a -= shift
			if room.intersects(Rect2(a, b - a).abs(), true):
				return false
	return true

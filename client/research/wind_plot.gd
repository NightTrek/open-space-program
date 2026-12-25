extends RefCounted

const UI = preload("res://client/program/palette.gd")
const Instruments = preload("res://core/research/instruments.gd")
const PLOT := Rect2(46, 481, 344, 98)


static func _pos(fraction: float, y: float, limit: float) -> Vector2:
	return PLOT.get_center() + Vector2((fraction - 0.5) * PLOT.size.x,
		-clampf(y / limit, -1.0, 1.0) * PLOT.size.y * 0.5)


static func _sample(canvas: Control, pos: Vector2, color: Color) -> void:
	canvas.draw_circle(pos, 8.0, Color(color, 0.16), true, -1.0, true)
	canvas.draw_circle(pos, 4.0, color, true, -1.0, true)
	canvas.draw_circle(pos, 2.0, UI.DARK, true, -1.0, true)


static func render(canvas: Control, state: Dictionary, now: float) -> void:
	var model: Dictionary = state.model
	var span := Instruments.PERIOD_S
	var limit := 6.0 if model.is_empty() else maxf(6.0, model.amplitude_mps * 1.15)
	canvas.draw_style_box(UI.box(Color("081927"), 6), PLOT.grow(6.0))
	for i in 9:
		var x := PLOT.position.x + PLOT.size.x * i / 8.0
		canvas.draw_line(Vector2(x, PLOT.position.y), Vector2(x, PLOT.end.y), Color(UI.EDGE, 0.65))
	for i in 5:
		var y := PLOT.position.y + PLOT.size.y * i / 4.0
		canvas.draw_line(Vector2(PLOT.position.x, y), Vector2(PLOT.end.x, y), UI.SUB if i == 2 else Color(UI.EDGE, 0.65))
	if model.is_empty():
		for row in state.shelf.values():
			var source: Dictionary = row.source
			if source.sensor != "wind" or now - source.epoch_s > span or not row.available:
				continue
			var fraction: float = 1.0 - (now - source.epoch_s) / span
			_sample(canvas, _pos(fraction, source.value, limit), UI.SEA if row.curated else UI.SUN)
		return
	var mean := PackedVector2Array()
	var upper := PackedVector2Array()
	var lower := PackedVector2Array()
	# One sample every two horizontal pixels. The plot is independent of
	# the simulation timestep and never drives a prediction.
	var n := ceili(PLOT.size.x * 0.5)
	for i in n + 1:
		var f := float(i) / n
		var m := Instruments.predict(model, now + f * span)
		mean.append(_pos(f, m.value, limit))
		upper.append(_pos(f, m.value + m.sigma, limit))
		lower.append(_pos(f, m.value - m.sigma, limit))
	# Individual strips remain well defined even when the uncertainty
	# envelope lies partly outside the vertical scale.
	for i in n:
		if upper[i].y != lower[i].y and upper[i + 1].y != lower[i + 1].y:
			canvas.draw_colored_polygon(PackedVector2Array([upper[i], upper[i + 1], lower[i + 1], lower[i]]),
				Color(UI.SEA, 0.28))
	canvas.draw_polyline(mean, UI.SEA, 2.5, true)
	var at := _pos(state.lull.wait_s / span, 0.0, limit)
	canvas.draw_dashed_line(Vector2(at.x, PLOT.position.y), Vector2(at.x, PLOT.end.y), UI.SUN, 1.3, 5)
	_sample(canvas, at, UI.SUN)

extends "res://client/projection/chart.gd"
## Bracket production calls without reimplementing projection or drawing.
## Timers cover CPU work only. Label placement and text drawing share a call.
var costs := {}


class Routes extends "res://client/projection/plot.gd":
	var labels_us := 0

	func _marks() -> void:
		var start := Time.get_ticks_usec()
		super()
		labels_us += Time.get_ticks_usec() - start

	func _draw() -> void:
		labels_us = 0
		var start := Time.get_ticks_usec()
		super()
		chart.costs.routes_us += Time.get_ticks_usec() - start - labels_us
		chart.costs.labels_us += labels_us


class Readout extends "res://client/projection/legend.gd":
	func _draw() -> void:
		var start := Time.get_ticks_usec()
		super()
		chart.costs.legend_us += Time.get_ticks_usec() - start


func _init() -> void:
	_plot.free()
	_legend.free()
	_plot = Routes.new()
	_legend = Readout.new()
	reset_costs()


func reset_costs() -> void:
	costs = {"sample_us": 0, "fit_us": 0, "projection_us": 0,
		"routes_us": 0, "labels_us": 0, "legend_us": 0}


func _sample() -> void:
	var start := Time.get_ticks_usec()
	super()
	costs.sample_us += Time.get_ticks_usec() - start


func _fit() -> void:
	var start := Time.get_ticks_usec()
	super()
	costs.fit_us += Time.get_ticks_usec() - start


func _render() -> void:
	var start := Time.get_ticks_usec()
	super()
	costs.projection_us += Time.get_ticks_usec() - start


func visible_counts() -> Dictionary:
	var icons := 0
	var tracks := 0
	var vertices := 0
	var labels := 0
	for trace in traces:
		icons += int(PLOT.grow(-8.0).has_point(project(trace.coast.initial)))
		var before := vertices
		for point in trace.screen:
			vertices += int(PLOT.has_point(point))
		tracks += int(vertices > before)
	for marker in markers.values():
		labels += int(PLOT.grow(-1.0).has_point(project(marker)))
	return {"icons": icons, "tracks_with_vertex": tracks, "vertices": vertices, "event_labels": labels}

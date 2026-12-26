extends RefCounted
## Worker owns a single prepared survey and can never submit a flight
## command. The UI collects completed jobs and discards obsolete results.
const Survey = preload("res://core/astrodynamics/survey.gd")
const Search = Survey.Search
var thread := Thread.new()
var waits: PackedFloat64Array
var spans: PackedFloat64Array
var _mutex := Mutex.new()
var _stopped := false
# A bound method does not keep its receiver alive until Thread starts.
# The owner retains this job until the result has been joined.
var _model: Survey


func start(model: Survey, delays: PackedFloat64Array, durations: PackedFloat64Array) -> bool:
	waits = delays.duplicate()
	spans = durations.duplicate()
	_model = model
	return thread.start(_model.search.bind(waits, spans, cancelled)) == OK


func cancel() -> void:
	_mutex.lock()
	_stopped = true
	_mutex.unlock()


func cancelled() -> bool:
	_mutex.lock()
	var stopped := _stopped
	_mutex.unlock()
	return stopped

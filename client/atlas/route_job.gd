extends RefCounted
## Worker owns a single prepared survey and can never submit a flight
## command. The UI collects completed jobs and discards obsolete results.
const Survey = preload("res://core/astrodynamics/survey.gd")
const Search = Survey.Search
const Parking = preload("res://core/astrodynamics/parking_survey.gd")
var thread := Thread.new()
var waits: PackedFloat64Array
var spans: PackedFloat64Array
var _mutex := Mutex.new()
var _stopped := false
var _pending: Array[Dictionary] = []
# A bound method does not keep its receiver alive until Thread starts.
# The owner retains this job until the result has been joined.
var _model: Survey


func start(model: Survey, delays: PackedFloat64Array, durations: PackedFloat64Array) -> bool:
	waits = delays.duplicate()
	spans = durations.duplicate()
	_model = model
	return thread.start(_scan) == OK


func _scan() -> Search.Result:
	if _model is Parking:
		return (_model as Parking).scan(waits, spans, cancelled, false, Callable(), _progress)
	return _model.search(waits, spans, cancelled)


# A worker only appends detached numerical measurements. Send each batch
# once. No scene nodes or pilot commands cross this thread boundary.
func _progress(cell: Dictionary) -> void:
	_mutex.lock()
	if not _stopped:
		_pending.append(cell)
	_mutex.unlock()


func take_progress() -> Array[Dictionary]:
	_mutex.lock()
	var cells := _pending
	_pending = []
	_mutex.unlock()
	return cells


func cancel() -> void:
	_mutex.lock()
	_stopped = true
	_mutex.unlock()


func cancelled() -> bool:
	_mutex.lock()
	var stopped := _stopped
	_mutex.unlock()
	return stopped

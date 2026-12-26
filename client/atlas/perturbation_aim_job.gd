extends RefCounted
## A cancellable search over frozen navigation data. Only detached
## observations and a final report cross the worker boundary.
const Aim = preload("res://core/astrodynamics/coast_aim.gd")
const Comparison = preload("res://core/astrodynamics/coast_comparison.gd")
const Frames = Comparison.Frames
const Forecast = Comparison.Forecast
var thread := Thread.new()
var _mutex := Mutex.new()
var _cancelled := false
var _pending := []


func start(frames: Frames.Context, frozen: Forecast, primary: Dictionary, target: Dictionary,
		settings: Dictionary, request: Dictionary) -> bool:
	var task := Aim.solve.bind(frames, frozen, primary.duplicate(), target.duplicate(),
		settings.duplicate(true), request.duplicate(true), cancelled, _publish)
	return thread.start(task, Thread.PRIORITY_LOW) == OK


func cancelled() -> bool:
	_mutex.lock()
	var stopped := _cancelled
	_mutex.unlock()
	return stopped


func cancel() -> void:
	_mutex.lock()
	_cancelled = true
	_mutex.unlock()


func _publish(trial: Dictionary) -> void:
	_mutex.lock()
	if not _cancelled:
		_pending.append(trial.duplicate(true))
	_mutex.unlock()


func drain() -> Array:
	_mutex.lock()
	var rows := _pending
	_pending = []
	_mutex.unlock()
	return rows

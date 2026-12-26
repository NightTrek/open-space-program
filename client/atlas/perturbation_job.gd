extends RefCounted
## Only the immutable edition, frozen segments and detached parameters
## cross this boundary. No view or live ship can be reached from here.
const Comparison = preload("res://core/astrodynamics/coast_comparison.gd")
const Frames = Comparison.Frames
const Forecast = Comparison.Forecast
var thread := Thread.new()
var _frames: Frames.Context
var _path: Forecast
var _primary := {}
var _target := {}
var _request := {}
var _mutex := Mutex.new()
var _cancelled := false


func start(frames: Frames.Context, frozen: Forecast, primary: Dictionary, target: Dictionary,
		request: Dictionary) -> bool:
	_frames = frames
	_path = frozen
	_primary = primary.duplicate()
	_target = target.duplicate()
	_request = request.duplicate(true)
	return thread.start(_measure, Thread.PRIORITY_LOW) == OK


func _measure() -> Dictionary:
	return Comparison.sample(_frames, _path, _primary, _target, _request, cancelled)


func cancelled() -> bool:
	_mutex.lock()
	var stopped := _cancelled
	_mutex.unlock()
	return stopped


func cancel() -> void:
	_mutex.lock()
	_cancelled = true
	_mutex.unlock()

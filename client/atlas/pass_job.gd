extends RefCounted
## No chart or flight nodes cross this boundary. Each job owns a frozen
## prediction, independent options, and a single cancellation flag.
const Report = preload("res://core/astrodynamics/pass_report.gd")
const Forecast = Report.Forecast
const Frames = Report.Frames
var thread := Thread.new()
var _mutex := Mutex.new()
var _stopped := false
var _frames: Frames.Context
var _path: Forecast
var _target: Variant
var _offset_s := 0.0
var _request: Dictionary


func start(frames: Frames.Context, path: Forecast, target: Variant, peer_offset_s: float,
		request: Dictionary) -> bool:
	_frames = frames
	_path = path
	_target = target
	_offset_s = peer_offset_s
	_request = request.duplicate()
	return thread.start(_measure) == OK


func _measure() -> Dictionary:
	var peer: Forecast = _target if _target is Forecast else null
	var key := peer.initial_key() if peer else _frames.key(_target)
	return Report.sample(_frames, _path, _path.initial_key(), key, peer, _offset_s,
		_request.first, _request.last, _request.seconds, _request.metres, _request.samples, cancelled)


func cancel() -> void:
	_mutex.lock()
	_stopped = true
	_mutex.unlock()


func cancelled() -> bool:
	_mutex.lock()
	var stopped := _stopped
	_mutex.unlock()
	return stopped

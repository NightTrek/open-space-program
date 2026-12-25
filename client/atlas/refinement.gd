extends RefCounted
## Worker owns a copy of the physical body. The caller cancels an obsolete
## request on any change of flight, tick, window, focus target or queue.
const Finite = preload("res://core/astrodynamics/finite.gd")
var thread := Thread.new()
var _mutex := Mutex.new()
var _stopped := false


func start(craft, clock_s: float, proposal: Dictionary) -> bool:
	var copy := Finite.Drive.clone(craft)
	return copy != null and thread.start(Finite.refine.bind(copy, clock_s, proposal.duplicate(true), cancelled)) == OK


func cancel() -> void:
	_mutex.lock()
	_stopped = true
	_mutex.unlock()


func cancelled() -> bool:
	_mutex.lock()
	var stopped := _stopped
	_mutex.unlock()
	return stopped

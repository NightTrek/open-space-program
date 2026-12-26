extends RefCounted
## Worker owns a copy of the physical body. The caller cancels an obsolete
## request on any change of flight, tick, window, focus target or queue.
const Finite = preload("res://core/astrodynamics/finite.gd")
const Correction = preload("res://core/astrodynamics/capture_search.gd")
var thread := Thread.new()
var _mutex := Mutex.new()
var _stopped := false


func start(craft, clock_s: float, proposal: Dictionary) -> bool:
	var copy := Finite.Drive.clone(craft)
	if not copy:
		return false
	var offer := proposal.duplicate(true)
	# Only the three-burn timing grid opts into physical alternatives
	# for a missed capture. Preserve the existing single-window result.
	if offer.has("correction_fraction") and offer.has("escape_s") and offer.nodes.size() == 3:
		var scales := PackedFloat64Array([0.5, 0.75])
		return thread.start(Correction.refine.bind(copy, clock_s, offer, scales, cancelled)) == OK
	return thread.start(Finite.refine.bind(copy, clock_s, offer, cancelled)) == OK


func cancel() -> void:
	_mutex.lock()
	_stopped = true
	_mutex.unlock()


func cancelled() -> bool:
	_mutex.lock()
	var stopped := _stopped
	_mutex.unlock()
	return stopped

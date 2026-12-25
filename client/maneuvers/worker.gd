extends RefCounted
## A rehearsal owns detached vehicles and a detached queue. The cancellation
## flag is the only mutable object read from both threads.
const Queue = preload("res://core/maneuvers/queue.gd")
var kind := ""
var thread := Thread.new()
var _mutex := Mutex.new()
var _cancelled := false


func start(task: String, ship, queue, peer, inputs: Array) -> String:
	kind = task
	var vehicle := Queue.Drive.clone(ship)
	var companion := Queue.Drive.clone(peer) if peer else null
	var draft := Queue.new()
	if not vehicle or (peer and not companion):
		return "Could not copy a flight for rehearsal."
	if not draft.restore(queue.snapshot(),vehicle):
		return draft.reason
	var err := thread.start(_run.bind(vehicle,draft,companion,inputs.duplicate()))
	return "" if err==OK else "Could not start the forecast worker."


func cancel() -> void:
	_mutex.lock()
	_cancelled = true
	_mutex.unlock()


func cancelled() -> bool:
	_mutex.lock()
	var result := _cancelled
	_mutex.unlock()
	return result


func _run(vehicle, draft, companion, inputs: Array) -> Dictionary:
	if kind=="solve":
		return draft.rendezvous(vehicle,companion,inputs[0],inputs[1],cancelled)
	return draft.preview(vehicle,inputs[0],160,companion,cancelled)

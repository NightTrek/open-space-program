extends RefCounted
## Only cancellation and progress cross the mutex. A worker owns its
## hardware copy and returns the complete offer after its thread joins.
const Landing = preload("res://core/descent/landing.gd")
const Targeted = preload("res://core/descent/target.gd")
var thread := Thread.new()
var _progress := {}
var _mutex := Mutex.new()
var _cancelled := false


func start(ship: Landing.Craft, delay: float, target := {}) -> String:
	var copy := Landing.Drive.clone(ship)
	if not copy:
		return "Could not isolate this flight."
	var task := Landing.plan.bind(copy, delay, cancelled)
	if target:
		task = Targeted.plan.bind(copy, delay, target.duplicate(true), cancelled, _report)
	var err := thread.start(task)
	return "" if err == OK else "The rehearsal worker did not start."


func cancel() -> void:
	_mutex.lock()
	_cancelled = true
	_mutex.unlock()


func cancelled() -> bool:
	_mutex.lock()
	var result := _cancelled
	_mutex.unlock()
	return result


func _report(trials: int, distance: float) -> void:
	_mutex.lock()
	_progress = {"trials": trials, "distance_m": distance}
	_mutex.unlock()


func progress() -> Dictionary:
	_mutex.lock()
	var copy := _progress.duplicate()
	_mutex.unlock()
	return copy

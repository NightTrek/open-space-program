extends "res://tests/maneuver_ui.gd"
## A fresh transfer supersedes the previous operation's message, not its own errors.

const REVIEW := "Review the 2 burns before replacing your plan. You can edit or undo before arming."
const INVALID := "Select a complete departure and capture to review."
const CANCELLED := "Forecast cancelled."
const REJECTED := "Cannot project this transfer on the current flight."


func _hint() -> String:
	return desk.ui.labels.hint.text


func _rejected(_craft, _nodes, _span, _samples, _companion, _progress, _offer) -> Dictionary:
	return {"ok": false, "reason": REJECTED}


func _exercise() -> void:
	# Obtain a complete departure and capture from the ordinary solver.
	tap("Target")
	await process_frame
	enter("Depart", "60")
	enter("Duration", "610")
	tap("Solve")
	check("status.solving", desk.working(), true)
	await settle()
	check("status.complete", desk.solution.get("ok", false) and desk.solution.get("nodes", []).size() == 2, true)
	if not desk.solution:
		return
	var proposal: Dictionary = desk.solution.duplicate(true)
	var original := proposal.duplicate(true)
	tap("Dismiss")
	tap("Burn")
	enter("Epoch", "120")
	enter("Forward", "2.25")
	tap("Apply")
	await settle()
	check("status.scheduled", burns.view(ship).nodes.size(), 1)
	var saved := burns.snapshot()
	var source := ship.snapshot()
	var peer := target.snapshot()
	var previous := actions.duplicate()

	# Two taps before the next frame prevent a worker completion race.
	tap("Preview")
	check("status.started", desk.working(), true)
	tap("Preview")
	check("status.cancelled", [desk.working(), _hint()], [false, CANCELLED])
	desk.hide()
	desk.show()
	refresh()
	check("status.still_cancelled", _hint(), CANCELLED)
	desk.review_transfer(proposal)
	check("status.fresh", _hint(), REVIEW)
	await settle()
	check("status.confirmed", _hint(), REVIEW)
	check("status.target", desk.ui.current, "Target")
	check("status.action", control("UsePair").is_visible_in_tree() and not control("UsePair").disabled, true)
	check("status.forecast", desk.trace.nodes.size(), 2)
	check("status.review", desk.solution == original, true)
	await capture("transfer_status")

	# An invalid handoff is still an error. Reopening or repainting alone
	# must not acknowledge it, even while the earlier solution is visible.
	desk.review_transfer({"ok": true, "nodes": [proposal.nodes.front()]})
	check("status.incomplete", _hint(), INVALID)
	refresh()
	await process_frame
	check("status.retained", _hint(), INVALID)
	check("status.keep_pair", desk.solution == original, true)
	desk.review_transfer(proposal)
	await settle()
	check("status.retry", _hint(), REVIEW)

	# The host can reject a projection after a successful handoff. Its new
	# reason must survive the next refresh. Only the failure is injected.
	burns.projector = _rejected
	desk.review_transfer(proposal)
	await settle()
	refresh()
	check("status.current_error", _hint(), REJECTED)
	burns.projector = Callable()
	desk.review_transfer(proposal)
	await settle()
	check("status.recovered", _hint(), REVIEW)
	check("status.proposal", proposal == original, true)
	check("status.queue", burns.snapshot() == saved and not burns.active(), true)
	check("status.clocks", ship.snapshot() == source and target.snapshot() == peer, true)
	check("status.commands", actions == previous, true)
	tap("UsePair")
	await settle()
	check("status.adopt", actions.slice(previous.size()), ["replace"])
	check("status.unarmed", burns.view(ship).nodes.size() == 2 and not burns.active(), true)
	tap("Undo")
	await settle()
	check("status.undo", burns.snapshot().nodes, saved.nodes)


func run() -> void:
	desk = Desk.new()
	desk.position = Vector2(0, 76)
	desk.size = Vector2(1280, 724)
	desk.command_requested.connect(command)
	ship = vehicle("Aurora", R, 0.0)
	target = vehicle("Quay", R + 8000.0, 0.002)
	burns = Queue.new()
	root.add_child(desk)
	refresh()
	await settle()
	await _exercise()
	check("status.count", checks, 25 if DisplayServer.get_name() == "headless" else 27)
	desk.queue_free()
	await process_frame
	print("DONE ", checks)
	quit(1 if failures else 0)

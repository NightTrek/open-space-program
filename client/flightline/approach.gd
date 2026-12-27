extends "res://client/berthing/transfer.gd"
## Adapts the two independent launches. The owner pauses the range while
## reviewing a plan. Only explicit commands can commit a draft or fly it.
const Approach = preload("res://core/flightline/approach.gd")
signal back
signal advance(seconds: float)
signal handoff(a: Dictionary, b: Dictionary, settings: Dictionary)
var plan := Approach.new()
var _deck
var _a := {}
var _b := {}
var _options := {}
var _budget := {}
var _forecast := false
var _task: Rehearsal
var _issue := ""


class Rehearsal:
	var thread := Thread.new()
	var _abandoned := false
	var _mutex := Mutex.new()

	func cancel() -> void:
		_mutex.lock()
		_abandoned = true
		_mutex.unlock()

	func stopped() -> bool:
		_mutex.lock()
		var value := _abandoned
		_mutex.unlock()
		return value


func connect_range(host: Control) -> void:
	_deck = host
	for field in [$Delay, $Span, $Gap]:
		field.text_changed.connect(_change)
	tapped.connect(_action)
	visibility_changed.connect(_visibility)
	set_process(false)


func present(a: Dictionary, b: Dictionary, options: Dictionary) -> bool:
	if not plan.attach(_deck.session.line, a.id, b.id, a.port, b.port):
		return false
	_a = a
	_b = b
	_options = options
	_budget = plan.departure()
	_issue = ""
	_forecast = false
	$Crew.text = "%02d  %s   →   %02d  %s" % [a.id, a.craft.state.name, b.id, b.craft.state.name]
	$Crew.tooltip_text = $Crew.text
	show()
	eye.select(0)
	sync_flight()
	return true


func working() -> bool:
	return _task != null


func _visibility() -> void:
	if not visible:
		if working():
			_task.cancel()
		plan.discard()


func _exit_tree() -> void:
	if working():
		_task.cancel()
		_task.thread.wait_to_finish()
		_task = null


func _change(_value: String) -> void:
	if working():
		_task.cancel()
	plan.discard()
	_issue = ""
	_forecast = false
	sync_flight()


func _rehearse() -> void:
	if working():
		_change("")
		return
	for field in [$Delay, $Span, $Gap]:
		if not field.text.strip_edges().is_valid_float():
			_issue = "Enter numbers for the departure delay, flight time and stop distance."
			return
	var job := plan.prepare($Delay.text.to_float(), $Span.text.to_float(), $Gap.text.to_float())
	_forecast = false
	if not job.is_valid():
		_issue = plan.reason
		return
	_task = Rehearsal.new()
	var task := job.bind(_task.stopped)
	if _task.thread.start(task) != OK:
		_task = null
		plan.discard()
		_issue = "The rehearsal worker could not start."
	else:
		set_process(true)


func _process(_delta: float) -> void:
	if not working() or _task.thread.is_alive():
		return
	var response = _task.thread.wait_to_finish()
	var aborted := _task.stopped()
	_task = null
	set_process(false)
	if not visible:
		return
	if not aborted:
		if not response is Dictionary:
			_issue = "The rehearsal did not return a trajectory."
		elif not plan.receive(response):
			_issue = plan.reason
		else:
			_forecast = true
			eye.reset()
	sync_flight()


func _action(code: String) -> void:
	_issue = ""
	match code:
		"Back":
			_deck.pause()
			back.emit()
			return
		"Live", "Arrival":
			_forecast = code == "Arrival"
			eye.reset()
		"Solve":
			if plan.installed:
				# Drop only the comparison. The accepted commands stay in
				# the normal burn queue until the pilot replaces them.
				_budget = plan.departure()
				_change("")
			else:
				_rehearse()
		"Use":
			if not plan.install():
				_issue = plan.reason
			else:
				_deck._last_event = -1
				_deck.refresh()
		"Arm":
			if not plan.arm():
				_issue = plan.reason
			else:
				_forecast = false
				eye.reset()
		"Fly":
			if _deck.busy():
				_deck.pause()
			elif plan.armed and plan.now():
				_forecast = false
				advance.emit(plan.result.world_epoch_s - _deck.session.line.clock_s)
		"Handoff":
			if plan.now():
				handoff.emit(_a, _b, _options)
			return
	sync_flight()


func _notice(busy: bool, arrived: bool) -> void:
	if _issue:
		advise(_issue, true)
	elif working():
		advise("Stopping rehearsal…" if _task.stopped() else "Flying two independent copies to the receiving collar…")
	elif arrived:
		var s := plan.now().view()
		advise("Live gap %s    ·    Tilt %.1f°    ·    Take control of both to begin alignment. Controllable thrust will stop." % [
			Glass.length_text(s.gap_m), s.alignment_deg])
	elif plan.armed:
		var dt: float = plan.result.world_epoch_s - _deck.session.line.clock_s
		advise(("Flying    ·    " if busy else "Armed    ·    ") + "%.2f s to handoff. Both vehicles remain independent." % dt)
	elif plan.installed:
		advise("Draft loaded. Arm to hand the chaser to its burn controller. You can also review or undo this draft in Burns.")
	elif _budget.target_pilot:
		advise("The target has an active pilot. Rehearsal holds its current controls. Its actual trajectory may change.", true)
	elif plan.result and plan.result.guidance.notices:
		advise("  ".join(plan.result.guidance.notices), true)
	elif plan.result and not plan.result.converged:
		advise("The closest trial missed the goal. Compare its errors or change the departure and travel times.", true)
	elif _budget.count > 0:
		advise("Loading replaces the chaser’s schedule (%d burns). Check the current plan in Burns before accepting." % _budget.count, true)
	elif _budget.automatic:
		advise("Arming will transfer control from the chaser’s current pilot to the maneuver controller.", true)
	elif plan.result:
		advise("The transfer aims for the moving collar. Check the arrival tilt before guiding the last few metres.")
	else:
		advise("Pick a gap ahead of the target. Rehearse on copies to see the cost, stopping error and arrival angle.")


func _describe_actions(busy: bool, arrived: bool) -> void:
	var preview := "Show the predicted handoff."
	if working():
		preview = "The predicted handoff is unavailable during calculation."
	elif $Arrival.disabled:
		preview = "Rehearse both burns to preview the handoff."
	elif busy:
		preview = "Show the predicted handoff without pausing the range."
	describe($Arrival, preview)
	$Use.text = "Replace schedule" if _budget.count else "Load both burns"
	describe($Use, "Replace the chaser’s schedule with these two burns as an unarmed draft."
		if _budget.count else "Load both burns as an unarmed draft for the chaser.")
	$Fly.text = "Pause" if busy else "Advance to handoff"
	describe($Fly, "Pause the range clock for all flights. Keep the burn schedule."
		if busy else "Advance all flights to the predicted handoff after cutoff.")

	# Keep the consequence visible alongside the locked fields, clear of warnings.
	$Comparison.visible = plan.installed
	$Supply.size.y = 22 if plan.installed else 43
	if plan.installed:
		$Solve.text = "New rehearsal"
		describe($Solve, "Pause the range before closing this comparison." if busy else
			"Close the comparison and unlock the fields. Keep the chaser’s burn schedule.")
		$Comparison.text = "New rehearsal keeps both burns in the draft."
		if arrived:
			$Comparison.text = "New rehearsal keeps the flight and its burn history."
		elif plan.armed:
			$Comparison.text = "New rehearsal leaves scheduled burns armed."
	elif working():
		$Solve.text = "Stop rehearsal"
		describe($Solve, "Stopping the calculation." if _task.stopped() else
			"Stop the calculation. Keep all live flights and scheduled burns unchanged.")
	else:
		$Solve.text = "Rehearse"
		describe($Solve, "Test both burns on independent copies of the two ships.")


func sync_flight(issue := "") -> void:
	if not visible or not _budget:
		return
	if issue:
		_issue = issue
	var live := plan.now()
	if not live:
		advise("The pair has changed. Return to the flight list and choose both ships again.", true)
		for button in [$Live, $Arrival, $Solve, $Use, $Arm, $Fly, $Handoff]:
			button.disabled = true
		return
	var busy: bool = _deck.busy()
	var arrived: bool = plan.armed and _deck.session.line.clock_s >= plan.result.world_epoch_s
	var prediction := _forecast and plan.predicted() != null
	$Supply.text = "%.2f m/s available    ·    %.3f kg usable    ·    %.1f N" % [
		_budget.available_mps, _budget.usable_kg, _budget.thrust_n]
	$Supply.tooltip_text = "Active propulsion at the start of this rehearsal"
	sample(plan.predicted() if prediction else live, prediction)
	costs(plan.result, plan.spent_kg() if plan.armed else 0.0, plan.armed)
	$Live.disabled = false
	$Arrival.disabled = plan.predicted() == null
	$Use.disabled = not plan.result or plan.installed
	$Arm.disabled = not plan.installed or plan.armed
	$Fly.disabled = not plan.armed or arrived
	$Handoff.disabled = not arrived or busy
	$Solve.disabled = busy or (working() and _task.stopped())
	_describe_actions(busy, arrived)
	for field in [$Delay, $Span, $Gap]:
		field.editable = not plan.installed
	emphasize("Solve", not plan.result)
	for button in [$Use, $Arm, $Fly, $Handoff]:
		emphasize(button.name, not button.disabled)
	_notice(busy, arrived)


func keyboard(event: InputEventKey) -> void:
	if event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		var focus := get_viewport().gui_get_focus_owner()
		if focus is LineEdit:
			focus.release_focus()
		else:
			_action("Back")
		get_viewport().set_input_as_handled()

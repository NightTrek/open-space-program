extends Control
## Burn desk. The host owns the vehicle, simulation clock and persistent
## maneuver queue. An unfinished edit is local until the pilot applies it.
signal command_requested(action: String, args: Dictionary)
signal advance(seconds: float)
signal play_requested(enabled: bool)
signal back()

const Plot = preload("res://client/maneuvers/plot.gd")
const Controls = preload("res://client/maneuvers/controls.gd")
const Queue = preload("res://core/maneuvers/queue.gd")
const Worker = preload("res://client/maneuvers/worker.gd")
const INVALID_BURN := "Use finite components and a nonnegative burn epoch."
const INVALID_DURATION := "Enter a nonnegative forecast duration in seconds."
const INVALID_STEP := "Enter a nonnegative time step in seconds."
const INVALID_TRANSFER := "Check the departure epoch and flight duration."
var plot := Plot.new()
var ui := Controls.new()
var ship
var queue
var peers := []
var target
var reading := {}
var trace := {}
var physical := false
var solution := {}
var selected_id := ""
var editing := {}
var running := false
var warning := ""
var dirty := false
var span_s := 0.0
var _forecast := false
var _forecast_error := ""
var _unfinished_edit := {}
var _recenter := false
var _refresh := false
var _workers := []
var _pending := ""
var _forecast_at := 0.0
var _source_stamp := []
var _target_stamp := []
var _last_transfer := []
var _loaded_text := []


func _ready() -> void:
	plot.position = Vector2(14,68)
	plot.size = Vector2(850,499)
	plot.desk = self
	add_child(plot)
	ui.desk = self
	ui.size = Vector2(1280,724)
	add_child(ui)
	visibility_changed.connect(_visibility)


func _visibility() -> void:
	if not is_visible_in_tree():
		_cancel()
	elif reading:
		ui.refresh()


func _exit_tree() -> void:
	_cancel()
	for job in _workers:
		job.thread.wait_to_finish()
	_workers.clear()


func _cancel() -> void:
	for job in _workers:
		job.cancel()


func working() -> bool:
	return _workers.any(func(job): return not job.cancelled())


func busy() -> bool:
	return _forecast or working()


func _process(_delta: float) -> void:
	for job in _workers.duplicate():
		if job.thread.is_alive():
			continue
		var result: Dictionary = job.thread.wait_to_finish()
		_workers.erase(job)
		if not job.cancelled() and is_visible_in_tree():
			# Both a solve and a rehearsal of its offer depend on the times.
			if (job.kind=="solve" or solution) and transfer_changed():
				continue
			_finish(job.kind,result)
	if _forecast and is_visible_in_tree() and not running:
		_forecast = false
		_predict()


# A Review or Use can replace the offer one input batch before the path.
# Describe the retained plot consistently in its legend and the readings.
func forecast_note() -> String:
	if not trace:
		return "Waiting for a forecast" if solution and _forecast else ""
	if not plot.result:
		return "Forecast unavailable"
	if trace.get("measured", false) and (_forecast or not solution.get("finite", false)):
		return "Previous trial"
	if _forecast_error or (_forecast and solution.get("finite", false)):
		return "Previous forecast"
	return ""


func _visibility_tag() -> String:
	if running:
		if trace and plot.result:
			return "Live positions   /   paths frozen at T+%.1f s" % _forecast_at
		return "Live positions   /   pause to forecast"
	if physical:
		return "Finite thrust    /    physical rehearsal"
	if on_deck():
		return "On deck    /    no free trajectory"
	var note := forecast_note()
	if note:
		return note
	if _invalid_burn():
		if _hold_epoch():
			return "Last valid forecast    /    finish the epoch"
		return "Scheduled burns only    /    check the burn fields"
	if solution:
		return "Rehearsed transfer    /    measured burns" if trace.get("measured", false) else "Transfer proposal    /    impulsive estimate"
	if firing() and not dirty:
		return "Remaining impulse    /    gravity only between burns"
	if dirty:
		return "Unsaved burn    /    impulsive estimate"
	return "Impulsive estimate    /    gravity only between burns"


func _show() -> void:
	if not warning:
		if _invalid_burn():
			warning = INVALID_BURN
		elif not running and not working() and not _valid_duration(ui.number("Horizon")):
			# A clock step refreshes the plot using the last valid span,
			# but the pilot may still have an unfinished duration in view.
			warning = INVALID_DURATION
	plot.observe(ship.state,target,_visibility_tag())
	ui.refresh()


func _draft(epoch: float) -> Dictionary:
	return {"id":"draft","epoch_s":epoch,"forward_mps":0.0,"outward_mps":0.0,"normal_mps":0.0}


func _select(id: String) -> void:
	selected_id = ""
	editing = _draft(reading.now_s+60.0)
	dirty = false
	for node in reading.nodes:
		if node.id==id:
			selected_id = id
			editing = node.duplicate()
			break
	ui.load_edit()
	_loaded_text = _burn_text()


func _burn_text() -> Array:
	return Controls.IDS.map(func(id): return ui.fields[id].text)


func has_burn_edit() -> bool:
	# A blank field or an extra zero can leave the numeric draft unchanged.
	return dirty or (not _loaded_text.is_empty() and _burn_text()!=_loaded_text)


func can_discard_draft() -> bool:
	return not selected_id and reading.nodes.is_empty() and not solution and has_burn_edit()


func discard_draft() -> void:
	if not can_discard_draft():
		return
	plot._release()
	ui.ruler._dragging = false
	_select("")
	# Retire the old marker and its handles synchronously. During Play
	# the next prediction waits for Pause.
	trace = {}
	plot.receive(ship.state,trace,"",false,false)
	ui.list_nodes()
	_revise()


func _invalid_burn() -> bool:
	return not solution and (ui.read_edit().is_empty() or not Queue.Schedule.valid(editing,ship.state.hz,true))


func _hold_epoch() -> bool:
	# While typing a time, the last marker can still steer the local edit.
	# Never hold a different row or suppress a pending flight refresh.
	return not running and not _forecast and not _refresh and plot.marker.get("id")==editing.id \
		and plot.marker.get("epoch_s")==editing.epoch_s and not is_finite(ui.number("Epoch")) \
		and ["Forward","Outward","Normal"].all(func(id): return is_finite(ui.number(id)))


func _choice(previous: Array) -> String:
	if _pending=="add":
		for row in reading.nodes:
			if not previous.any(func(n): return n.id==row.id):
				return row.id
	if reading.nodes.any(func(n): return selected_id==n.id):
		return selected_id
	return reading.nodes.front().id if reading.nodes else ""


func _signature(other) -> Array:
	if not other:
		return []
	var s: Dictionary = other.state
	return [other,other.launch_epoch_s(),s.elapsed_s,s.position_m.duplicate(),s.velocity_mps.duplicate()]


func present(craft, burns, others: Array = [], playing := false, message := "") -> void:
	if not craft or craft.state.is_empty() or not burns:
		return
	var initial: bool = ship!=craft or queue!=burns or reading.is_empty()
	var was_running := running
	var previous: Array = reading.get("nodes",[])
	var old: float = reading.get("now_s",-1.0)
	var was_armed: bool = reading.get("armed",false)
	ship = craft
	queue = burns
	reading = queue.view(ship)
	running = playing
	var companions := []
	for other in others:
		if other and other!=ship and not other.state.is_empty() and not companions.has(other):
			companions.append(other)
	if initial or companions!=peers:
		peers = companions
		if initial or not peers.has(target):
			target = peers.front() if peers else null
		ui.list_peers()
	var stamp := _signature(target)
	var source := _signature(ship)
	source.append_array([reading.usable_kg,reading.thrust_n,reading.wheel_nm])
	var moved: bool = old!=reading.now_s or stamp!=_target_stamp or source!=_source_stamp
	_target_stamp = stamp
	_source_stamp = source
	var revised: bool = initial or previous!=reading.nodes
	if initial:
		_recenter = true
		trace = {}
		_forecast_at = reading.now_s
		var orbit := Plot.Coast.new()
		orbit.read(ship.state, ship.launch_epoch_s())
		span_s = ceilf(orbit.span_s*10.0)/10.0 if orbit.span_s>0.0 and is_finite(orbit.span_s) else 600.0
		ui.reset(span_s)
	var accepted: bool = _pending!="" and message.is_empty()
	# A successful command can carry a launch reminder on the pad.
	var requested := _pending in ["add","edit","remove","undo","replace","clear"]
	if revised or (accepted and requested):
		# A drag captured against the old queue must not steer its successor.
		if plot._pull:
			plot._release()
		ui.ruler._dragging = false
		if initial or requested or not has_burn_edit():
			_select(_choice(previous))
		elif selected_id and not reading.nodes.any(func(n): return n.id==selected_id):
			# The selected burn flew. Keep its edit local with no live target.
			selected_id = ""
			editing.id = "draft"
			dirty = true
		ui.list_nodes()
	if revised or moved or was_armed!=reading.armed or was_running!=running or accepted:
		_cancel()
		physical = false
		solution = {}
		_forecast = not running
		_refresh = _refresh or initial or moved
		warning = ""
		if running and initial:
			plot.receive(ship.state,{},selected_id,true,true)
			_recenter = false
	if accepted and _pending=="replace":
		ui.tab("Burn")
	if message:
		warning = message
	_pending = ""
	_show()


func camera_changed() -> void:
	ui.camera_changed()


func _revise(hold_plot := false) -> void:
	_cancel()
	solution = {}
	physical = false
	warning = ""
	_forecast = not running and not hold_plot
	_show()


func pick_node(id: String) -> void:
	if not reading.nodes.any(func(n): return n.id==id):
		return
	# A partial field may leave the numeric draft clean. Pressing its own
	# tick to drag must not reload the saved row before the first motion.
	if id==selected_id and ui.ruler._dragging and _invalid_burn():
		return
	_select(id)
	ui.tab("Burn")
	ui.list_nodes()
	_revise()


func new_burn(epoch := -1.0) -> void:
	selected_id = ""
	editing = _draft(epoch if epoch>=0.0 else reading.now_s+60.0)
	dirty = true
	ui.tab("Burn")
	ui.load_edit()
	ui.list_nodes()
	_revise()


func drag_component(key: String, value: float) -> void:
	var hold := key!="epoch_s" and _hold_epoch()
	if not hold and _invalid_burn():
		return
	if key!="epoch_s" and plot.marker.get("id")!=editing.id:
		return
	editing[key] = value
	dirty = true
	if hold:
		# Other components can contain new text the incomplete time kept
		# out of the numeric draft. Update only the handle being dragged.
		var id: String = Controls.IDS[Controls.FIELDS.find(key)]
		ui.fields[id].text = String.num(value,12)
	else:
		ui.load_edit()
	_revise(hold)


func set_epoch(epoch: float) -> void:
	drag_component("epoch_s",epoch)


func field_changed() -> void:
	var parsed: Dictionary = ui.read_edit()
	if parsed.is_empty():
		_unfinished_edit = editing
		_revise(_hold_epoch())
		return
	var repaired := is_same(_unfinished_edit,editing)
	_unfinished_edit = {}
	if parsed==editing:
		if warning==INVALID_BURN:
			_revise()
		else:
			# Another warning can outlive an unfinished component. The plot
			# may still show only the saved queue or a held epoch. Refresh
			# this row, keeping any outstanding problem and any offer.
			if repaired and not (running or solution or physical):
				_forecast = true
				if not working() and _repaired_input():
					warning = ""
			# Even an extra trailing zero is an edit protected on the map.
			ui.refresh()
		return
	editing = parsed
	dirty = true
	_revise()


static func _valid_duration(value: float) -> bool:
	return is_finite(value) and value>=0.0


func _transfer_times() -> Array:
	var departure: float = ui.number("Depart")
	var duration: float = ui.number("Duration")
	return [departure, duration] if is_finite(departure) and is_finite(duration) else []


func _repaired_input() -> bool:
	if warning==INVALID_STEP:
		return _valid_duration(ui.number("Interval"))
	return warning==INVALID_TRANSFER and not _transfer_times().is_empty()


func horizon_changed(request := "") -> bool:
	var value: float = ui.number("Horizon")
	if not _valid_duration(value):
		var forecasting := request in ["preview", "solve"]
		if working() or (running and not forecasting):
			return false
		# Submitting the duration can retire a Step or transfer input
		# error once repaired. Typing alone keeps the previous response.
		if forecasting or not warning or (request=="submit" and _repaired_input()):
			# Plot transfer ignores the unfinished draft on the Burn tab.
			warning = INVALID_BURN if request=="preview" and _invalid_burn() else INVALID_DURATION
			ui.refresh()
		return false
	if value!=span_s:
		span_s = value
		_revise()
	elif warning==INVALID_DURATION or (request=="submit" and not running and not working() and _repaired_input()):
		# The existing plot already covers this span. Keep its draft and
		# any rehearsal or transfer intact while restoring the usual hint.
		warning = "" if running or busy() else _forecast_error
		_show()
	return true


func choose_peer(index: int) -> void:
	target = peers[index] if index>=0 and index<peers.size() else null
	_target_stamp = _signature(target)
	_revise()


func firing() -> bool:
	return reading.progress.get("started_s",-1.0)>=0.0


func on_deck() -> bool:
	return ship.state.phase in ["pad","runway","secured"] and not reading.nodes and not (dirty or solution or physical)


func proposed() -> Array:
	if solution:
		var transfer: Array = solution.nodes.duplicate(true)
		for i in transfer.size():
			transfer[i].id = "offer-%d"%i
		return transfer
	var rows: Array = reading.nodes.duplicate()
	if not dirty or _invalid_burn():
		return rows
	var index := rows.find_custom(func(n):return n.id==selected_id)
	if index<0:
		rows.append(editing)
	else:
		rows[index] = editing
	# A live engine consumes the current maneuver first. Only the tail
	# can be rescheduled, even if a draft entered a past epoch.
	var active: String = reading.active_id if firing() else ""
	rows.sort_custom(func(a,b):
		if active and (a.id==active or b.id==active):
			return a.id!=b.id and a.id==active
		if a.epoch_s!=b.epoch_s:
			return a.epoch_s<b.epoch_s
		if a.id=="draft" or b.id=="draft":
			return a.id!=b.id and b.id=="draft"
		return Queue.Schedule.earlier(a,b))
	return rows


func _predict() -> void:
	var out: Dictionary
	if solution or (dirty and not _invalid_burn()):
		var rows := proposed()
		if not solution and firing() and selected_id==reading.active_id:
			warning = "The engine is firing. Add a later burn or disarm to interrupt this one."
			out = queue.estimate(ship,span_s,160,target)
		else:
			out = queue.project(ship,rows,span_s,160,target,{} if solution else reading.progress,solution)
	else:
		out = queue.estimate(ship,span_s,160,target)
	_accept(out,false)


func _accept(result: Dictionary, finite: bool) -> void:
	# A failed estimate can leave a chart from an earlier edit. Keep the
	# warning separate so another input message cannot relabel that chart.
	_forecast_error = ""
	if not result.get("ok",false):
		_forecast_error = result.get("reason","Could not compute the orbit.")
		warning = _forecast_error
		physical = false
		if _recenter:
			plot.receive(ship.state,{},selected_id,true,true)
			_recenter = false
		_show()
		return
	trace = result
	physical = finite
	_forecast_at = reading.now_s
	var active := selected_id if selected_id else ("draft" if dirty else "")
	# A fresh estimate of the saved queue cannot supply handles for
	# unfinished fields, even when the saved epoch happens to match.
	if _invalid_burn():
		active = ""
	plot.receive(ship.state,trace,active,_recenter,_refresh)
	_refresh = false
	_recenter = false
	_show()


func send(action: String, args: Dictionary = {}) -> void:
	if action=="replace" and transfer_changed():
		return
	_cancel()
	_pending = action
	command_requested.emit(action,args)


func apply() -> void:
	var row: Dictionary = ui.read_edit()
	if row.is_empty() or not Queue.Schedule.valid(row,ship.state.hz,true):
		warning = INVALID_BURN
		ui.refresh()
		return
	if selected_id:
		send("edit",row)
	else:
		row.erase("id")
		send("add",row)


func toggle_arm() -> void:
	send("cancel" if reading.armed else "arm")


func advance_by(seconds: float) -> void:
	if not is_finite(seconds) or seconds<0.0:
		warning = INVALID_STEP
		ui.refresh()
		return
	advance.emit(seconds)


func to_node() -> void:
	for node in reading.nodes:
		if node.epoch_s>reading.now_s:
			advance_by(node.epoch_s-reading.now_s)
			return
	warning = "There is no scheduled future burn."
	ui.refresh()


# Delete can change the displayed times before text_changed. Recheck
# their numeric values before publishing or accepting a companion offer.
func transfer_changed() -> bool:
	if _last_transfer and _last_transfer!=_transfer_times():
		_last_transfer = []
		_revise()
		return true
	return false


func _rehearsal():
	if _invalid_burn():
		warning = INVALID_BURN
		return null
	if not (dirty or solution):
		return queue
	var source := Queue.new()
	if firing() and not solution:
		# Preserve the impulse already delivered and the engine controller.
		# A speculative tail edit must not change any live command or state.
		var copy = Queue.Drive.clone(ship)
		if not copy or not source.restore(queue.snapshot(),copy):
			warning = source.reason if copy else "Could not copy this flight."
			return null
		var row := editing.duplicate()
		if not selected_id:
			row.erase("id")
		if source.command(copy,"edit" if selected_id else "add",row):
			return source
	elif source.command(ship,"replace",{"nodes":proposed()}):
		return source
	warning = source.reason
	return null


func start_work(kind: String) -> void:
	if working():
		_cancel()
		warning = "Forecast cancelled."
		ui.refresh()
		return
	# Retire a stale offer before a new solve can overwrite its inputs.
	if solution:
		transfer_changed()
	if not horizon_changed(kind):
		return
	var inputs := [span_s]
	if kind=="solve":
		if not target:
			warning = "Choose a companion flight first."
			ui.refresh()
			return
		inputs = _transfer_times()
		if inputs.is_empty():
			warning = INVALID_TRANSFER
			ui.refresh()
			return
	if running:
		play_requested.emit(false)
	if running:
		warning = "Pause to run a fresh forecast."
		ui.refresh()
		return
	var source = _rehearsal() if kind=="preview" else queue
	if not source:
		ui.refresh()
		return
	if kind=="solve":
		_last_transfer = inputs
	elif not solution:
		_last_transfer = []
	var job := Worker.new()
	warning = job.start(kind,ship,source,target,inputs)
	if not warning:
		_workers.append(job)
	ui.refresh()


func review_transfer(proposal: Dictionary) -> void:
	# Endpoints are departure and capture. Interplanetary solutions may
	# also pass through correction burns. Only explicit adoption saves them.
	if not proposal.get("ok", false) or proposal.get("nodes", []).size() < 2:
		warning = "Select a complete departure and capture to review."
		ui.refresh()
		return
	_cancel()
	warning = ""
	_recenter = true
	# Atlas proposals are independent of the hidden companion fields.
	_last_transfer = []
	_finish("solve", proposal.duplicate(true))
	ui.tab("Target")
	_show()


func dismiss_transfer() -> void:
	_recenter = true
	_revise()


func _finish(kind: String, result: Dictionary) -> void:
	if not result.get("ok",false):
		warning = result.get("reason","Could not finish the forecast.")
		ui.refresh()
		return
	if kind=="solve":
		solution = result
		physical = false
		var finish: float = solution.get("arrival_s", solution.nodes.back().epoch_s) - reading.now_s
		if finish>span_s:
			span_s = finish
			# Fit both burns without replacing an unfinished edit made
			# while the transfer was being computed.
			if _valid_duration(ui.number("Horizon")):
				ui.horizon(span_s,true)
		_forecast = true
	else:
		if dirty or solution:
			var rows := proposed()
			for i in result.nodes.size():
				result.nodes[i].id = rows[i].id
		_forecast = false
		_accept(result,true)

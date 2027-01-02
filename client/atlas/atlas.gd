extends Control
## A preview owns no authority over the pilot, fleet clock or maneuver
## journal. The range host alone accepts navigation and clock requests.
signal back()
signal advance(seconds: float)
signal play_requested(enabled: bool)
signal plan_requested(epoch_s: float, peer)
signal proposal_requested(proposal: Dictionary)

const Destinations = preload("res://core/astrodynamics/destinations.gd")
const Forecast = preload("res://core/astrodynamics/forecast.gd")
const Relative = preload("res://core/astrodynamics/relative.gd")
const Elements = preload("res://core/astrodynamics/elements.gd")
const WindowSolver = preload("res://core/astrodynamics/window.gd")
const GravityStudy = preload("res://client/atlas/perturbation.gd")
const Routes = preload("res://client/atlas/routes.gd")
const Refinement = preload("res://client/atlas/refinement.gd")
const PassView = preload("res://client/atlas/pass_view.gd")
const Plot = preload("res://client/atlas/plot.gd")
const Console = preload("res://client/atlas/console.gd")
const System = Forecast.System
const Coast = Forecast.Coast
const F = System.F
# Keep the body tree and all queries in the same catalogue edition.
var frames := Destinations.Frames.vela()
var destinations := Destinations.new(frames, Forecast.Origins.HOME)
var _air := {}
var _rotation := {}
var plot := Plot.new()
var console := Console.new()
var ship
var peers := []
var _flight_ids := {}
var _keys := {}
var _passes: PassView
var _gravity: GravityStudy
var peer_paths := []
var primary := ""
var focus_id := ""
var _isolated_peer
var target_id := ""
var target_index := -1
var frame_mode := "local"
var clock_s := 0.0
var span_s := 0.0
var end_s := 0.0
var cursor_s := 0.0
var pinned := false
var running := false
var coast := Forecast.new()
var proposed := Forecast.new()
var rows := []
var marks := []
var nodes := {}
var nearest := {}
var reading := {}
var solution := {}
var delay_error := ""
var warning := "":
	get:
		return warning if warning else delay_error
var trail := []
var _stamp := []
var _jobs := []
var _routes: Routes
var _revision := 0
var _manual_span := false
var _queue


func _ready() -> void:
	for id in destinations.ids():
		var env := Forecast.Origins.frame_environment(destinations.key(id))
		if env:
			_air[id] = System.Orbit.boundary(env)
			_rotation[id] = env.rotation_rps
	size = Vector2(1280, 724)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var background := ColorRect.new()
	background.color = Color("06121e")
	background.size = size
	add_child(background)
	plot.name = "Plot"
	plot.position = Vector2(14, 62)
	plot.size = Vector2(900, 500)
	plot.atlas = self
	add_child(plot)
	console.name = "Console"
	console.size = size
	console.atlas = self
	add_child(console)
	visibility_changed.connect(_visibility)


func atmosphere_m(id: String) -> float:
	return _air.get(id, 0.0)


func rotation_rps(id: String) -> Array:
	# A flight can carry a local override. Other globes keep their
	# own edition's spin regardless of the selected camera origin.
	var angular: Array = ship.state.environment.rotation_rps if ship and id == primary else _rotation.get(id, F.ZERO)
	return angular.duplicate()


func _visibility() -> void:
	if not is_visible_in_tree():
		_cancel()
	elif ship:
		plot.refresh()
		console.refresh()


func _exit_tree() -> void:
	_cancel()
	for job in _jobs:
		job.thread.wait_to_finish()
	_jobs.clear()


func _cancel() -> void:
	_close_routes()
	_close_passes()
	_close_gravity()
	for job in _jobs:
		job.cancel()


func working() -> bool:
	if _gravity and _gravity.visible and _gravity.working():
		return true
	if _passes and _passes.visible and _passes.working():
		return true
	if _routes and _routes.visible and _routes.working():
		return true
	return _jobs.any(func(job): return not job.cancelled())


func _process(_delta: float) -> void:
	for job in _jobs.duplicate():
		if job.thread.is_alive():
			continue
		var result: Dictionary = job.thread.wait_to_finish()
		_jobs.erase(job)
		if job.cancelled() or not is_visible_in_tree():
			continue
		if not result.ok:
			warning = result.reason
			console.refresh()
			continue
		# Retain a manually moved pin. Follow the estimated capture
		# through to the actual measured cutoff when still selected.
		if cursor_s == solution.arrival_s - coast.elapsed_s:
			cursor_s = result.arrival_s - coast.elapsed_s
			span_s = maxf(span_s, cursor_s)
		solution = result
		warning = ""
		_rebuild(false)


func _signature(actor) -> Array:
	var s: Dictionary = actor.state
	return [actor, s.tick, s.hz, s.position_m.duplicate(), s.velocity_mps.duplicate(), s.phase,
		s.environment.duplicate(true), s.thrust_n, s.contact_count, s.mass_kg, s.partial_tick]


func flight_number(index: int) -> int:
	return _flight_ids.get(peers[index], index + 1)


func frame_label() -> String:
	var owner = _isolated_peer if _isolated_peer else ship
	if focus_id == "local" and _flight_ids.has(owner):
		return "Flight %02d   /   isolated" % _flight_ids[owner]
	return focus_id.capitalize() + "   /   inertial"


func present(craft, others: Array, epoch_s: float, burns, playing: bool,
		flight_ids: Dictionary = {}, frame_keys: Dictionary = {}) -> void:
	if not craft or craft.state.is_empty():
		return
	var initial: bool = ship != craft
	var old_target = target_peer()
	var new_peers := []
	var ids := flight_ids.duplicate()
	var keys := frame_keys.duplicate(true)
	var stamp := [_signature(craft), epoch_s, burns, playing, ids, keys]
	for other in others:
		if other and other != craft and other not in new_peers and not other.state.is_empty():
			new_peers.append(other)
			stamp.append(_signature(other))
	var draft: Dictionary = burns.view(craft) if burns else {}
	stamp.append_array([draft.get("nodes", []), draft.get("progress", {}), draft.get("armed", false),
		draft.get("available_mps"), draft.get("exhaust_mps")])
	if stamp == _stamp:
		return
	_stamp = stamp
	_cancel()
	solution = {}
	warning = ""
	ship = craft
	_queue = burns
	clock_s = epoch_s
	running = playing
	reading = draft
	var previous := primary
	# A missing or mismatched catalogue can still show the local conic.
	# Never borrow another edition's transfer tables or relative motion.
	_keys = {}
	for actor in [ship] + new_peers:
		if keys.has(actor):
			var declared: Variant = keys[actor]
			if declared is Dictionary and declared.is_empty():
				_keys[actor] = {}
			elif frames.has(declared) and Forecast.Origins.frame_environment(declared) == actor.state.environment:
				_keys[actor] = declared
			else:
				_keys[actor] = {}
				warning = "The supplied frame differs from the flight. Its trajectory is shown in isolation."
	var key: Variant = _keys.get(ship)
	primary = System.primary(craft.state.environment) if key == null else key.get("body_id", "")
	if not primary:
		primary = "local"
	var changed: bool = peers != new_peers or ids != _flight_ids
	_flight_ids = ids
	peers = new_peers
	if initial or previous != primary:
		target_index = -1
		target_id = destinations.suggested(primary)
		focus_id = primary
		_isolated_peer = null
		frame_mode = "local"
		trail = []
		_manual_span = false
		pinned = false
		delay_error = ""
		cursor_s = 0.0
	elif changed and old_target:
		target_index = peers.find(old_target)
		target_id = "peer-%d" % target_index if target_index >= 0 else primary
		if target_index < 0 and not destinations.has(target_id):
			target_id = destinations.suggested(primary)
	if not _manual_span:
		var arc := Coast.new()
		if not arc.read(craft.state):
			return
		span_s = arc.span_s if arc.span_s > 0.0 and is_finite(arc.span_s) else 3600.0
		if reading.get("nodes", []):
			span_s += maxf(0.0, reading.nodes.back().epoch_s - craft.state.elapsed_s)
	if initial or changed or previous != primary:
		console.destinations()
	_rebuild(initial or previous != primary)


func _observe() -> void:
	var p: Array = ship.state.position_m
	if trail and trail.back().tick >= ship.state.tick:
		return
	# Translate the trail at the same solved instant as its NOW marker.
	# The range clock can already include part of the next solver tick.
	var sample := {"tick": ship.state.tick, "position_m": p.duplicate(), "epoch_s": coast.world_s}
	if trail.size() >= 2:
		# Keep sparse points on nearly straight stretches. This only
		# simplifies the history drawing, never the active trajectory.
		var a: Array = trail[-2].position_m
		var d := F.add(p, a, -1.0)
		var chord := F.add(trail[-1].position_m, a, -1.0)
		if F.norm(F.cross(d, chord)) <= F.norm(d) * 0.5 and F.dot(d, chord) >= F.dot(chord, chord):
			trail.pop_back()
	trail.append(sample)


func target_peer():
	return peers[target_index] if target_index >= 0 and target_index < peers.size() else null


func target():
	return peer_paths[target_index] if target_peer() else target_id


func selects_body(id: String) -> bool:
	return target_index < 0 and target_id == id


func choose_target(value: Variant, focus_now := false) -> void:
	if _set_target(value):
		_cancel()
		solution = {}
		warning = ""
		_rebuild(false, focus_now)
	elif focus_now:
		# A repeated or stale pick still refits the current target.
		focus("target")


func _set_target(value: Variant) -> bool:
	# A flight index and a body's string ID occupy separate namespaces.
	# Preserve the legacy display token without ever parsing it as input.
	if value is int:
		if value < 0 or value >= peers.size() or target_index == value:
			return false
		target_index = value
		target_id = "peer-%d" % value
	else:
		if not destinations.has(value) or selects_body(value):
			return false
		target_index = -1
		target_id = value
	return true


func _rebuild(reframe: bool, focus_now := false) -> void:
	_close_gravity()
	_close_passes()
	# Finished forecasts can still be in use by a pass worker. Replace
	# them as a set so rebuilding the chart never mutates a reader's path.
	coast = Forecast.new(_keys.get(ship))
	proposed = Forecast.new(_keys.get(ship))
	peer_paths = []
	if not coast.build(ship.state, clock_s, span_s):
		warning = coast.reason
		return
	_observe()
	for peer in peers:
		var path := Forecast.new(_keys.get(peer))
		path.build(peer.state, clock_s, span_s)
		peer_paths.append(path)
	if _isolated_peer:
		var index := peers.find(_isolated_peer)
		if focus_id != "local":
			_isolated_peer = null
		elif index < 0 or peer_paths[index].primary != "local":
			# The focused local origin disappeared or became identified.
			_isolated_peer = null
			focus_id = primary
			frame_mode = "local"
			reframe = true
	var plans: Array = solution.get("nodes", reading.get("nodes", []))
	if solution.get("finite", false):
		if not proposed.rehearse(ship.state, clock_s, span_s, solution):
			warning = proposed.reason
	elif plans and not proposed.build(ship.state, clock_s, span_s, plans, {} if solution else reading.get("progress", {})):
		warning = proposed.reason
	end_s = maxf(coast.end_s, proposed.end_s)
	cursor_s = clampf(cursor_s, 0.0, end_s)
	var other = target()
	var pole := []
	if other is Forecast and other.legs and other.primary == primary and can_scan():
		var peer_coast: Coast = other.legs.front().coast
		if peer_coast.inclination_deg != null:
			pole = peer_coast.normal
	elif other is String and System.BODIES.has(other) and System.BODIES[other].parent == primary:
		pole = Elements.NORTH
	nodes = Elements.nodes(coast.legs.front().coast, pole) if pole else {}
	if focus_now:
		# Resolve the frame from the new peer paths. Focus samples and
		# fits that view, so the old frame needs no intermediate sample.
		focus("target")
		return
	_sample()
	if reframe:
		plot.fit(frame_mode)
	plot.refresh()
	console.refresh()


func prediction() -> Forecast:
	return proposed if proposed.legs else coast


func orbit_snapshot() -> Dictionary:
	var path := prediction()
	if cursor_s > path.end_s:
		path = coast
	var row := path.at(cursor_s)
	if not row:
		return {}
	var leg: Dictionary = path.legs.back()
	for i in range(path.legs.size() - 1, -1, -1):
		if cursor_s >= path.legs[i].start_s:
			leg = path.legs[i]
			break
	var env: Dictionary = ship.state.environment if leg.primary == primary else System.environment(leg.primary)
	var values: Dictionary
	if leg.coast.kind == "Grounded" or (leg.coast.kind != "Firing" and cursor_s == leg.start_s):
		values = Elements.describe(leg.coast, env.mu)
	else:
		row.environment = env
		values = Elements.read(row)
	values.primary = leg.primary
	values.firing = leg.coast.kind == "Firing"
	return values


## "Local" is a label for one isolated origin. Only the flight whose
## origin we focused can supply positions there, including its own burns.
func plots_ship() -> bool:
	return not _isolated_peer if focus_id == "local" else primary != "local"


func plots_peer(index: int) -> bool:
	return peers[index] == _isolated_peer if focus_id == "local" else peer_paths[index].primary != "local"


func _sample() -> void:
	rows.clear()
	marks.clear()
	nearest = {}
	var transit := focus_id == destinations.root_id
	for i in peer_paths.size():
		if not plots_peer(i):
			continue
		var series: Array = peer_paths[i].paths(45 if running else 90, focus_id, cursor_s, transit)
		for path in series:
			path.role = "peer"
			path.index = i
			rows.append(path)
	if not plots_ship():
		console.events()
		return
	for forecast in [coast, proposed]:
		if not forecast.legs:
			continue
		var series: Array = forecast.paths(72 if running else 216, focus_id, cursor_s, transit)
		for path in series:
			path.role = "coast" if forecast == coast else "plan"
			rows.append(path)
		if forecast != prediction():
			continue
		for event in forecast.events:
			var mark: Dictionary = forecast.at(event.time_s, focus_id)
			if mark:
				mark.kind = event.kind
				if event.kind == "BURN":
					# Two scheduled burns can share one instant.
					mark.burn_index = event.index
					if solution:
						mark.title = "Depart" if event.index == 0 else ("Capture" if event.index + 1 == solution.nodes.size() else "Correct")
				mark.destination = event.get("destination", "")
				marks.append(mark)
		nearest = Relative.closest(forecast, target(), series) if forecast.end_s > 0.0 and can_scan() else {}
	if nodes:
		for key in ["ascending", "descending"]:
			var n: Dictionary = nodes[key]
			if n and n.time_s <= coast.legs.front().finish_s:
				var point := coast.at(n.time_s, focus_id)
				if point:
					point.kind = "AN" if key == "ascending" else "DN"
					marks.append(point)
	if nearest and nearest.interior and not selects_body(primary):
		var pass_by := prediction().at(nearest.time_s, focus_id)
		if pass_by:
			pass_by.kind = "CLOSEST"
			marks.append(pass_by)
	marks.sort_custom(func(a, b): return a.time_s < b.time_s)
	console.events()


func _transfer_frame() -> String:
	# Siblings share their parent. A moon and its planet share the
	# planet's frame in either direction.
	return primary if System.BODIES[target_id].parent == primary else System.BODIES[primary].parent


func _scheduled_transfer() -> bool:
	if not pinned or target_index >= 0 or target_id == destinations.root_id:
		return false
	# Compare covers outbound and sibling routes. A moon can also return to its parent.
	if not can_compare() and System.BODIES.get(primary, {}).get("parent") != target_id:
		return false
	var frame := _transfer_frame()
	var selected := false
	var between_worlds := false
	for event in proposed.events:
		if event.kind == "BURN":
			if event.time_s == cursor_s and event.primary in [primary, frame, target_id]:
				selected = true
				between_worlds = event.primary == frame and _sibling()
			if selected and event.primary == target_id:
				return true
		elif between_worlds and event.time_s > cursor_s and event.kind in ["ENCOUNTER", "ESCAPE"]:
			# Span can end before capture. For a burn between siblings,
			# the next gravity crossing already identifies the approach.
			between_worlds = false
			if event.kind == "ENCOUNTER" and event.primary == frame \
					and event.destination == target_id:
				return true
	return false


func focus(mode: String) -> void:
	if mode == "transfer" and not solution and not _scheduled_transfer():
		mode = "local"
	frame_mode = mode
	_isolated_peer = null
	match mode:
		"system":
			focus_id = destinations.root_id
		"target":
			var peer = target_peer()
			focus_id = peer_paths[peers.find(peer)].primary if peer else target_id
			if focus_id == "local":
				_isolated_peer = peer
		"moons":
			focus_id = destinations.home_id
		"transfer":
			focus_id = _transfer_frame()
		_:
			focus_id = primary
	_sample()
	plot.fit(mode)
	plot.refresh()
	console.refresh()


func now() -> void:
	delay_error = ""
	inspect(0.0, false)


func inspect(t: float, lock: bool) -> void:
	var past := cursor_s
	if lock or pinned:
		delay_error = ""
	pinned = lock and end_s > 0.0
	cursor_s = clampf(t, 0.0, end_s)
	for path in [coast, proposed]:
		for leg in path.legs:
			var period = leg.coast.period_s
			if period != null and leg.duration_s > period and floorf((cursor_s - leg.start_s) / period) != floorf((past - leg.start_s) / period):
				_sample()
				break
	plot.refresh()
	console.refresh()


func duration(seconds: float) -> void:
	if not is_finite(seconds) or seconds <= 0.0 or not is_finite(clock_s + seconds):
		warning = "Enter a positive forecast duration in seconds."
		console.refresh()
		return
	span_s = seconds
	_manual_span = true
	warning = ""
	_rebuild(false)


func plan() -> void:
	if _queue and ship:
		var when := maxf(ship.state.elapsed_s, coast.elapsed_s + cursor_s)
		plan_requested.emit(when, target_peer())


func delay_s() -> float:
	return cursor_s - coast.pending_s


func can_jump() -> bool:
	return pinned and delay_error.is_empty() and delay_s() > 0.0


func jump() -> void:
	# Focus loss may reject an edit during the very click that asks to advance.
	if can_jump():
		advance.emit(delay_s())


func _sibling() -> bool:
	var current: Dictionary = System.BODIES.get(primary, {})
	var target_body: Dictionary = System.BODIES.get(target_id, {})
	return target_id != primary and not current.is_empty() and not target_body.is_empty() \
		and not current.parent.is_empty() and current.parent == target_body.parent


func can_compare() -> bool:
	return target_index < 0 and System.BODIES.has(target_id) and (System.BODIES[target_id].parent == primary or _sibling())


func can_scan() -> bool:
	if not prediction().legs or not frames.has(prediction().initial_key()):
		return false
	if target_peer():
		return frames.has(target().initial_key())
	return destinations.has(target_id)


func can_study() -> bool:
	var path := prediction()
	return target_index < 0 and destinations.has(target_id) and frames.has(path.initial_key()) \
		and path.end_s > 0.0 and not path.legs.is_empty() and path.legs[0].coast.kind != "Grounded"


func _vessel_name() -> String:
	var title: String = ship.state.name
	if _flight_ids.has(ship):
		title += "  #%s" % _flight_ids[ship]
	return title


func open_gravity() -> void:
	if not can_study() or working():
		return
	if running:
		play_requested.emit(false)
	_cancel()
	if not _gravity:
		_gravity = GravityStudy.new()
		_gravity.name = "Gravity"
		_gravity.hide()
		_gravity.closed.connect(_close_gravity)
		add_child(_gravity)
	plot.hide()
	console.hide()
	var path := prediction()
	_gravity.present(frames, path, path.initial_key(), destinations.key(target_id), _vessel_name())


func _close_gravity() -> void:
	if _gravity and _gravity.visible:
		_gravity.dismiss()
		plot.show()
		console.show()
		console.refresh()
		console.focus_gravity()


func open_passes() -> void:
	if not can_scan() or working():
		return
	if running:
		play_requested.emit(false)
	_cancel()
	if not _passes:
		_passes = PassView.new()
		_passes.name = "Passes"
		_passes.hide()
		_passes.closed.connect(_close_passes)
		_passes.pinned.connect(_pin_pass)
		add_child(_passes)
	var peer = target_peer()
	var title := _vessel_name()
	var interval := 0.0
	if peer:
		title += "   →   %s  #%d" % [peer.state.name, flight_number(peers.find(peer))]
		# Each observer has integrated up to the shared range clock minus
		# its own pending time. Avoid subtracting two large epochs.
		interval = prediction().peer_offset_s(target())
	else:
		title += "   →   " + destinations.label(target_id)
	var kind := "Ballistic coast"
	if prediction() == proposed:
		kind = "Measured burns" if solution.get("finite", false) else "Impulse plan"
	plot.hide()
	console.hide()
	_passes.present(frames, prediction(), target(), interval, title, kind)


func _close_passes() -> void:
	if _passes and _passes.visible:
		_passes.dismiss()
		plot.show()
		console.show()
		console.refresh()


func _pin_pass(time_s: float) -> void:
	_close_passes()
	inspect(time_s, true)


func compare(altitude_m: float, earliest_s: float) -> void:
	if primary == "local" or target_index >= 0:
		return
	if running:
		play_requested.emit(false)
	_cancel()
	var survey: Routes.Survey = Routes.Parking.new() if _sibling() else Routes.Survey.new()
	_revision += 1
	var revision := str(_revision)
	if not is_finite(earliest_s) or earliest_s < 0.0:
		warning = "Choose a nonnegative earliest departure."
	elif not survey.prepare(ship.state, clock_s, target_id, altitude_m, reading, revision):
		warning = survey.reason
	else:
		if not _routes:
			_routes = Routes.new()
			_routes.name = "Routes"
			_routes.hide()
			_routes.closed.connect(_close_routes)
			_routes.preview.connect(_accept_route)
			add_child(_routes)
		plot.hide()
		console.hide()
		_routes.present(survey, earliest_s, ship.state.name)
		return
	console.refresh()


func _close_routes() -> void:
	if _routes and _routes.visible:
		_routes.dismiss()
		plot.show()
		console.show()
		console.refresh()


func _accept_route(offer: Dictionary) -> void:
	_close_routes()
	_display(offer)


func find_window(altitude_m: float, earliest_s: float) -> void:
	if primary == "local" or target_index >= 0:
		return
	if running:
		play_requested.emit(false)
	_cancel()
	solution = {}
	warning = ""
	_display(WindowSolver.solve(ship.state, clock_s, target_id, altitude_m, earliest_s, reading))


func _display(offer: Dictionary) -> void:
	warning = ""
	if offer.ok:
		solution = offer
		var r: float = System.BODIES[target_id].radius_m + offer.target_altitude_m
		var period := TAU * sqrt(r * r * r / System.BODIES[target_id].mu)
		span_s = solution.arrival_s - coast.elapsed_s + period
		pinned = true
		delay_error = ""
		cursor_s = solution.arrival_s - coast.elapsed_s
		focus_id = _transfer_frame()
		frame_mode = "transfer"
	else:
		warning = offer.reason
	_rebuild(offer.ok)


func refine() -> void:
	if working():
		_cancel()
		warning = "Rehearsal cancelled."
	elif solution:
		var job := Refinement.new()
		if job.start(ship, clock_s, solution):
			_jobs.append(job)
			warning = ""
		else:
			warning = "Could not start the rehearsal."
	console.refresh()


func review() -> void:
	if solution and not working():
		proposal_requested.emit(solution.duplicate(true))


func keyboard(event: InputEventKey) -> void:
	if not event.pressed or event.echo or not is_visible_in_tree():
		return
	if _gravity and _gravity.visible:
		_gravity.keyboard(event)
		return
	if _passes and _passes.visible:
		_passes.keyboard(event)
		return
	if _routes and _routes.visible:
		_routes.keyboard(event)
		return
	var field := get_viewport().gui_get_focus_owner()
	if field is LineEdit:
		if event.keycode == KEY_ESCAPE:
			console.revert(field)
			field.release_focus()
			get_viewport().set_input_as_handled()
		return
	match event.keycode:
		KEY_ESCAPE, KEY_M:
			back.emit()
		KEY_N:
			plan()
		KEY_SPACE:
			play_requested.emit(not running)
		KEY_F:
			focus(frame_mode)
		_:
			return
	get_viewport().set_input_as_handled()


func clear_offer() -> void:
	_cancel()
	solution = {}
	warning = ""
	_rebuild(false)

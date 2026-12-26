extends "res://client/atlas/atlas.gd"
## Read the live range and forward an inspection to the finite burn desk.
## Neither inspecting a time nor reviewing a solution may arm a pilot.
var _deck


func connect_range(host: Control) -> void:
	_deck = host
	plan_requested.connect(_plan)
	proposal_requested.connect(_review)


func sync_flight(issue := "") -> void:
	var line = _deck.session.line
	var ids := {}
	var keys := {}
	for launch in line.flights:
		ids[launch.bodies[0]] = launch.id
		keys[launch.bodies[0]] = launch.primary_key(0)
	if line.active():
		keys[line.active()] = line.primary_key()
	present(line.active(), line.companions(), line.clock_s, line.burns(), _deck.busy() or _deck.rate > 0.0, ids, keys)
	if issue:
		warning = issue
		console.refresh()


func _plan(epoch_s: float, peer) -> void:
	var planner = _deck.open_planner()
	if planner:
		if peer:
			planner.choose_peer(planner.peers.find(peer))
		planner.new_burn(epoch_s)


func _review(proposal: Dictionary) -> void:
	var planner = _deck.open_planner()
	if planner:
		planner.review_transfer(proposal)

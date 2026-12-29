extends RefCounted
## Physical vehicles share a local range clock. Each flight owns the immutable
## blueprint it launched with. Every release adds a separately integrated body.
const Flight = preload("res://core/flightline/flight.gd")
const Pointing = preload("res://core/flightline/pointing.gd")
const Records = preload("res://core/flightline/records.gd")
const Craft = preload("res://core/rigid/craft.gd")
const BurnQueue = preload("res://core/maneuvers/queue.gd")
const Berths = preload("res://core/flightline/berths.gd")
const Formation = Berths.Formation
const Pair = Berths.Pair
const LEGACY := "flightline/1"
const VERSION := "flightline/2"
const COUPLED := "flightline/3"
const STEERING := "flightline/4"
const AIRCRAFT := "flightline/5"
const SITES := "flightline/6"
const PADS := "flightline/7"
const Origins = Flight.Origins
const Placement = Flight.Placement
var serial := 0
var flights := []
var selected := -1
var focus := 0
var clock_s := 0.0
var reason := ""
var _berths := Berths.new()
var _site := Origins.HOME.duplicate()
# An old home-only session retains its exact format. Once an operator
# chooses another site, retain explicit identities even if they later
# return home and retire their other flights.
var _record_origins := false
var _pad := Placement.DEFAULT.duplicate()
var _record_pads := false
var _frames := Flight.History.Frames.vela()


func _reject(text: String) -> bool:
	reason = text
	return false


func active():
	return flights[selected].bodies[focus] if selected >= 0 else null


func pieces() -> Array:
	return flights[selected].bodies if selected >= 0 else []


func blueprint() -> Dictionary:
	return flights[selected].blueprint.duplicate(true) if selected >= 0 else {}


func mass_kg() -> float:
	var total := 0.0
	for body in pieces():
		total += body.state.mass_kg
	return total


func select(index: int, piece := 0) -> bool:
	if index < 0 or index >= flights.size() or piece < 0 or piece >= flights[index].bodies.size():
		return _reject("Select a flight and one of its pieces.")
	selected = index
	focus = piece
	reason = ""
	return true


## Resolve the selected piece. A stage may still orbit the launch world
## after the primary has crossed into a different gravitational frame.
func primary_key() -> Dictionary:
	return current().primary_key(focus) if active() else {}


func primary_id() -> String:
	return primary_key().get("body_id", "")


func navigation_frame(target := {}) -> Dictionary:
	return current().navigation_frame(focus, _frames, target) if active() else {}


func current() -> Flight:
	return flights[selected] if selected >= 0 else null


func retire(index: int) -> bool:
	if index < 0 or index >= flights.size():
		return _reject("Choose a test flight to retire.")
	var link := _formation(flights[index].id)
	if link and not _berths.end(link):
		return _reject(_berths.reason)
	# Cancel before removing the target. A later launch can occupy the
	# same array index, but is a different physical article.
	for watcher in flights:
		if watcher.attitude.target_id == flights[index].id:
			watcher.release_attitude()
	flights.remove_at(index)
	if index < selected:
		selected -= 1
	elif index == selected:
		selected = mini(selected, flights.size() - 1)
		focus = 0
	reason = ""
	return true


func computer():
	return current().pilot if selected >= 0 and focus == 0 else null


## One description of who can command the selected body, shared by
## the flight controls and every full-width instrument.
func control_owner() -> String:
	if selected < 0:
		return "none"
	if focus:
		return "detached"
	var link := _formation()
	if link:
		return "locked" if link.locked else "berthing"
	if current().aircraft.active():
		return "aircraft"
	if current().pilot.active():
		return "ascent"
	if current().burns.active():
		return "burn"
	return "attitude" if current().attitude.active() else "manual"


func aircraft() -> Flight.Aircraft:
	return current().aircraft if selected >= 0 and focus == 0 else null


func fly_aircraft(action: String, args: Dictionary = {}) -> bool:
	if not aircraft():
		return _reject("Select a primary vehicle for the aircraft pilot.")
	match action:
		"engage":
			if not args.get("mode") is String or not args.get("options", {}) is Dictionary \
					or args.size() != 1 + int(args.has("options")):
				return _reject("Choose a flight path and its optional settings.")
			var options: Dictionary = args.get("options", {})
			var link := _formation()
			if link:
				var trial := Flight.Aircraft.new()
				if not trial.engage(active(), args.mode, options):
					return _reject(trial.reason)
				if not _berths.end(link):
					return _reject(_berths.reason)
			if not current().take_aircraft(args.mode, options):
				return _reject(current().reason)
		"cancel", "stage":
			if args:
				return _reject("Staging and releasing the pilot take no settings.")
			if action == "stage":
				return command("stage")
			current().release_aircraft()
		_:
			return _reject("Choose an aircraft command.")
	reason = ""
	return true


func attitude() -> Flight.Attitude:
	return current().attitude if selected >= 0 and focus == 0 else null


func attitude_targets() -> Array:
	return Pointing.companions(current() if focus == 0 else null, flights)


func steer(action: String, args: Dictionary = {}) -> bool:
	if not attitude():
		return _reject("Select a primary vehicle for steering.")
	match action:
		"engage":
			# Validate against the same-time pair before changing either
			# flight. Only an accepted request may transfer control.
			var candidate := Pointing.prepare(current(), flights, args)
			if not candidate.active():
				return _reject(candidate.reason)
			var link := _formation()
			if link and not _berths.end(link):
				return _reject(_berths.reason)
			current().take_heading(candidate)
		"cancel":
			if args:
				return _reject("Cancelling steering takes no arguments.")
			current().release_attitude()
		"damping":
			if args.size() != 1 or not Craft.F.number(args.get("value")) or args.value < 0.0 or args.value > 1.0:
				return _reject("Choose a normalized damping value.")
			return command("damping", args.value)
		_:
			return _reject("Choose a steering command.")
	reason = ""
	return true


func burns() -> BurnQueue:
	return current().burns if selected >= 0 and focus == 0 else null


func companions() -> Array[Craft]:
	var primaries: Array[Craft] = []
	for flight in flights:
		primaries.append(flight.bodies[0])
	return primaries


func _formation(id := 0) -> Formation:
	if id == 0:
		if selected < 0 or focus != 0:
			return null
		id = current().id
	return _berths.by_id.get(id)


func berthing(id := 0) -> Pair:
	var link := _formation(id)
	return link.pair if link else null


func berth_ids(id := 0) -> Array:
	var link := _formation(id)
	return link.ids() if link else []


func pair_flights(primary_id: int, target_id: int, primary_port := 0, target_port := 0, settings := {}) -> bool:
	var primary: Flight
	var target: Flight
	for flight in flights:
		if flight.id == primary_id:
			primary = flight
		if flight.id == target_id:
			target = flight
	if not _berths.connect_flights(primary, target, primary_port, target_port, settings):
		return _reject(_berths.reason)
	return select(flights.find(primary))


func rehearse(lead: Dictionary = {}, receiver: Dictionary = {}, primary_port := 0, target_port := 0,
		setup: Dictionary = {}) -> bool:
	var link := _berths.rehearse(lead, receiver, primary_port, target_port, setup, clock_s, serial)
	if not link:
		return _reject(_berths.reason)
	serial += 2
	flights.append_array([link.lead, link.receiver])
	return select(flights.size() - 2)


func berth(action: String, args: Dictionary = {}) -> bool:
	var link := _formation()
	if not link:
		return _reject("Select a primary vehicle in a berthing approach.")
	reason = ""
	return _berths.command(link, action, args) or _reject(_berths.reason)


func burn(action: String, args: Dictionary = {}) -> bool:
	if not burns():
		return _reject("Select the primary vehicle to plan a maneuver.")
	var link := _formation()
	if link and action == "arm" and not _berths.arm(link, current(), args):
		return _reject(_berths.reason)
	reason = ""
	return current().burn(action, args) or _reject(current().reason)


## The selected site applies only to future launches. Existing bodies
## keep their reference frame and immutable origin through later changes.
func launch_site() -> Dictionary:
	var result := Origins.describe(_site)
	result.pad = _pad.duplicate()
	return result


func place_pad(key: Variant, pad: Variant) -> bool:
	var point := Placement.resolve(pad)
	if not key is Dictionary or key != _site or not Origins.environment(key):
		return _reject("Select the body again before placing this launch point.")
	if not point:
		return _reject("Check the launch coordinates and true bearing.")
	_pad = point
	_record_pads = _record_pads or _pad != Placement.DEFAULT
	_record_origins = _record_origins or _record_pads
	reason = ""
	return true


func select_site(key: Variant) -> bool:
	var selected_site := Origins.describe(key)
	if not selected_site:
		return _reject("The launch site or its catalog edition is not available.")
	if _site != selected_site.key:
		_pad = Placement.DEFAULT.duplicate()
	_site = selected_site.key
	_record_origins = _record_origins or _site != Origins.HOME
	reason = ""
	return true


func launch(blueprint_data: Dictionary) -> bool:
	if serial == 0x7fffffffffffffff:
		return _reject("The launch counter cannot represent another flight.")
	var flight := Flight.new()
	if not flight.launch(blueprint_data, clock_s, _site, _pad):
		return _reject(flight.reason)
	serial += 1
	flight.id = serial
	flights.append(flight)
	return select(flights.size() - 1)


func guide(target_m: float, heading_deg: Variant = null) -> bool:
	if not computer():
		return _reject("Select the primary vehicle for guidance.")
	var link := _formation()
	if link and not _berths.guide(link, current(), target_m, heading_deg):
		return _reject(_berths.reason)
	reason = ""
	return current().guide(target_m, heading_deg) or _reject(current().reason)


func command(id: String, value := 0.0) -> bool:
	if selected < 0:
		return _reject("Choose a flight first.")
	var link := _formation()
	if link and id != "analysis" and not _berths.accept(link, current(), id, value):
		return _reject(_berths.reason)
	reason = ""
	return current().command(focus, id, value) or _reject(current().reason)


func advance(seconds: float) -> bool:
	return _step(seconds, clock_s + seconds, false)


func advance_to(epoch_s: float) -> bool:
	return _step(epoch_s - clock_s, epoch_s, true)


# A primary advanced outside the range can cross a tick boundary while its
# age is still within one tick of the clock. Check each owner's local stamp
# before the first flight can move or consume fuel.
func _same_pilot_tick(flight: Flight) -> bool:
	if flight.pilot.active():
		var s: Dictionary = flight.bodies[0].state
		return flight.pilot.state.tick == s.tick and flight.pilot.state.hz == s.hz
	if flight.attitude.active():
		return flight.attitude.matches_clock(flight.bodies[0])
	if flight.burns.active():
		return flight.burns.matches_clock(flight.bodies[0])
	return true


func _step(seconds: float, finish: float, absolute: bool) -> bool:
	if not is_finite(seconds) or seconds < 0 or not is_finite(finish):
		return _reject("Check the elapsed time.")
	if seconds == 0 and not absolute:
		reason = ""
		return true
	for flight in flights:
		if flight.steering_count() > 1:
			return _reject("Conflicting flight controls. Choose manual control to reset the pilots.")
		if flight.aircraft.active() and not flight.aircraft.matches(flight.bodies[0]):
			return _reject("The aircraft changed. Take manual control before continuing.")
		var link := _formation(flight.id)
		if link and not link.ready():
			return _reject("Check the two approach vehicles, controllers and gravity frame.")
		for body in flight.bodies:
			if absf(body.state.elapsed_s - (clock_s - flight.epoch_s)) >= 1.0 / body.state.hz:
				return _reject("Flight and range clocks disagree.")
			var end_tick: float = (finish - flight.epoch_s) * body.state.hz if absolute \
				else body.state.tick + seconds * body.state.hz
			if end_tick >= 9223372036854775808.0:
				return _reject("The flight clock cannot represent that instant.")
		if not _same_pilot_tick(flight):
			return _reject("Guidance and flight clocks disagree.")
	# A repeated absolute stop still needs the checks above. Rebuilding a
	# flight age from the range clock can turn rounding into a pilot command.
	if seconds == 0.0:
		reason = ""
		return true
	var tracking := Pointing.new(flights)
	if not tracking.active():
		return _slice(seconds, finish, absolute, tracking)
	# Absolute stops keep all controllers on the same solved epoch, even
	# when the new launch started halfway through a companion's tick.
	while clock_s < finish:
		var end := tracking.until(finish)
		if end <= clock_s:
			return _reject("The tracking interval is below range clock precision.")
		if not _slice(end - clock_s, end, true, tracking):
			return false
	return true


# Check every clock before the first controller moves. Paired primaries
# use the lead clock. Their released stages still integrate independently.
func _reachable(seconds: float, finish: float, absolute: bool) -> bool:
	for flight in flights:
		var link := _formation(flight.id)
		if link and flight == link.lead and not link.can_advance(seconds, finish, absolute):
			if not absolute:
				return _reject("Check the receiving vehicle's clock.")
			return _reject("The flight clock cannot represent the requested interval.")
		if not absolute:
			continue
		var age: float = finish - flight.epoch_s
		for i in range(1 if link else 0, flight.bodies.size()):
			var s: Dictionary = flight.bodies[i].state
			if Craft.absolute_tick(age * s.hz) < s.tick:
				return _reject("The physical vehicle has not reached that tick.")
	return true


func _slice(seconds: float, finish: float, absolute: bool, tracking: Pointing) -> bool:
	if (absolute or not _berths.by_id.is_empty()) and not _reachable(seconds, finish, absolute):
		return false
	for flight in flights:
		var link := _formation(flight.id)
		if link and flight == link.lead and not link.advance(seconds, finish, absolute):
			return _reject(link.pair.reason)
		if not flight.advance(seconds, finish - flight.epoch_s if absolute else -1.0, link != null, tracking.sample(flight)):
			return _reject(flight.reason)
	clock_s = finish
	reason = ""
	return true


func snapshot() -> Dictionary:
	var out := {"schema": VERSION, "serial": serial, "clock_s": clock_s, "selected": selected, "focus": focus,
		"flights": flights.map(func(flight): return flight.snapshot())}
	if _berths.history:
		out.schema = COUPLED
		out.berths = _berths.snapshot(flights)
	for entry in out.flights:
		if entry.has("aircraft"):
			out.schema = AIRCRAFT
			break
		if entry.has("attitude"):
			out.schema = STEERING
	if _record_origins:
		out.schema = SITES
		out.site = _site.duplicate(true)
		for i in flights.size():
			out.flights[i].origin = flights[i].origin.duplicate(true)
	if _record_pads:
		out.schema = PADS
		out.pad = _pad.duplicate()
		for i in flights.size():
			out.flights[i].pad = flights[i].pad.duplicate()
	return out


func restore(raw: Variant) -> bool:
	if not raw is Dictionary or raw.get("schema") not in [PADS, SITES, AIRCRAFT, STEERING, COUPLED, VERSION, LEGACY]:
		return false
	var placed: bool = raw.schema == PADS
	if placed != raw.has("pad"):
		return false
	var point := Placement.read(raw.get("pad", Placement.DEFAULT))
	if not point:
		return _reject("The saved launch coordinates are invalid.")
	var multiple: bool = placed or raw.schema == SITES
	if multiple != raw.has("site"):
		return false
	var next_site := Origins.describe(raw.get("site", Origins.HOME))
	if not next_site:
		return _reject("The saved launch site or its catalog edition is not available.")
	var aircraft_record: bool = raw.schema == AIRCRAFT
	var steering: bool = raw.schema == STEERING
	var coupled: bool = raw.schema == COUPLED or ((multiple or aircraft_record or steering) and raw.has("berths"))
	if coupled != raw.has("berths"):
		return false
	var legacy: bool = raw.schema == LEGACY
	if not Records.time_valid(raw.get("clock_s")) or not raw.get("flights") is Array:
		return false
	if (legacy and raw.has("serial")) or (not legacy and not Records.index_valid(raw.get("serial"))):
		return false
	if not Records.index_valid(raw.get("focus")):
		return false
	if raw.flights.is_empty():
		if raw.get("selected") != -1 or raw.focus != 0:
			return false
	elif not Records.index_valid(raw.get("selected")) or raw.selected >= raw.flights.size():
		return false
	var loaded := []
	var last_id := 0
	var counter := int(raw.flights.size() if legacy else raw.serial)
	for entry in raw.flights:
		if not entry is Dictionary or multiple != entry.has("origin"):
			return _reject("A saved flight is missing its original launch site or uses the wrong format.")
		if placed != entry.has("pad"):
			return _reject("The saved flight has incompatible launch coordinates.")
		var restored := Records.read(entry, raw.clock_s, loaded.size() + 1 if legacy else 0)
		if not restored:
			return _reject("Flight history does not match the assembled vehicles.")
		if restored.id <= last_id or restored.id > counter:
			return _reject("Launch numbers disagree with the range history.")
		if not loaded.is_empty() and restored.epoch_s < loaded.back().epoch_s:
			return _reject("Launch times disagree with the range history.")
		last_id = restored.id
		loaded.append(restored)
	if not loaded.is_empty() and raw.focus >= loaded[int(raw.selected)].bodies.size():
		return false
	var owns_stick := false
	var owns_aircraft := false
	for f in loaded:
		if f.attitude.active():
			owns_stick = true
		if f.aircraft.active():
			owns_aircraft = true
	if not multiple and aircraft_record != owns_aircraft:
		return _reject("Saved aircraft pilots disagree with the active launches.")
	if (not multiple and not aircraft_record and steering != owns_stick) or not Pointing.new(loaded).valid():
		return _reject("Saved attitude controllers disagree with the active launches.")
	var berths := Berths.new()
	if not berths.read(loaded, raw.get("berths", []), coupled):
		return _reject("The saved approaches must match both launch histories and their physical vehicles.")
	_berths = berths
	_site = next_site.key
	_pad = point
	_record_pads = placed
	_record_origins = multiple
	flights = loaded
	serial = counter
	selected = int(raw.selected)
	focus = int(raw.focus)
	clock_s = float(raw.clock_s)
	reason = ""
	return true

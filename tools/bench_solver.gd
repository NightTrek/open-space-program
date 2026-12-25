extends SceneTree
## Standalone flight solver measurements. No timing is a test criterion.
## godot --headless -s tools/bench_solver.gd -- [--trace | --profile | --orbit] [--thread-time] [samples]
const Craft := preload("res://core/rigid/craft.gd")
const Catalog := preload("res://core/parts/catalog.gd")
const Library := preload("res://core/drafting/library.gd")
const Computer := preload("res://core/autopilot/computer.gd")
const Frames := preload("res://core/rigid/frame.gd")
const Assembly := preload("res://core/rigid/assembly.gd")
const Airframe := preload("res://core/rigid/airframe.gd")
const Wheels := preload("res://core/rigid/wheels.gd")
const Contact := preload("res://core/rigid/contact.gd")
const Orbit := preload("res://core/rigid/orbit.gd")
const Propulsion := preload("res://core/rigid/propulsion.gd")
const Cases := ["spire", "swift", "bank", "booster", "array", "instruments", "coast"]
const High := {"position_m": [0.0, 1615000.0, 0.0], "velocity_mps": [0.0, 290.0, -70.0],
	"angular_rps": [0.07, 0.12, 0.18]}
const Days102 := 102.0 * 86400.0
static var _thread_time := false


static func specimen(kind: String) -> Craft:
	var book := Library.new()
	var initial := {}
	if kind in ["swift", "bank"]:
		if not book.example("swift"):
			return null
	if kind == "booster" and not book.bench.edit(book.bench.selected, {"fill": 0.001}):
		return null
	if kind == "array":
		# Six rings of power storage built through the same authoring API as the bays.
		var tank := book.bench.selected
		for i in 6:
			var offset := Vector3(1.0, (i - 2.5) * 1.4, 0.0)
			if not book.bench.place("cell", tank, "starboard",
					{"symmetry": "radial", "count": 16, "translate_m": offset}):
				return null
	match kind:
		"coast":
			initial = {"position_m": [0.0, 1750000.0, 0.0],
				"velocity_mps": [0.0, 0.0, -sqrt(2.4e13 / 1750000.0)]}
		"bank":
			initial = {"position_m": [0.0, 1603500.0, 0.0],
				"velocity_mps": [2.0, 3.0, -142.0], "angular_rps": [0.015, 0.11, 0.02]}
		"booster", "array", "instruments":
			initial = High.duplicate(true)
			initial.analysis = kind == "instruments"
	var craft := Craft.new()
	if not craft.configure(book.bench.resolved(), initial):
		return null
	if kind == "coast":
		return craft
	craft.stage()
	if kind == "booster":
		# Exhaust the last 20 kg in flight, then release the spent stage.
		if not craft.command("throttle", 1.0) or not craft.advance(1.0) or not craft.state.starved:
			return null
		var pieces := craft.stage()
		if pieces.size() != 1 or pieces[0].state.fuel_kg != 0.0:
			return null
		return pieces[0]
	if not craft.command("throttle", 1.0):
		return null
	if kind == "bank":
		craft.command("roll", -0.21)
		craft.command("gear", 0.0)
	if kind in ["instruments", "array"]:
		craft.command("pitch", 0.07)
	return craft


static func _record(hash_state: HashingContext, craft: Craft, events: Array) -> void:
	hash_state.update(var_to_bytes([craft.state, craft.snapshot(), craft.reason, events]))
	events.clear()


# Differential mode writes complete-state fingerprints, including intermediate
# readouts, snapshots, event arguments, a partial tick and a mid-flight reload.
static func trace(kind: String, craft: Craft) -> String:
	var hash_state := HashingContext.new()
	hash_state.start(HashingContext.HASH_SHA256)
	var events := []
	var observer := func(message: String, at: float): events.append([message, at])
	_record(hash_state, craft, events)
	for i in 120:
		if i == 31 and kind != "coast":
			craft.command("pitch", -0.13)
			_record(hash_state, craft, events)
		if i == 56:
			var twin := Craft.new()
			if not twin.restore(craft.snapshot()):
				return ""
			craft = twin
			_record(hash_state, craft, events)
		if i == 84 and kind == "spire":
			var pieces := craft.stage()
			if pieces.size() != 1:
				return ""
			_record(hash_state, pieces[0], events)
			_record(hash_state, craft, events)
		if i == 93 and kind != "coast":
			craft.command("cut")
			craft.command("parachute")
			_record(hash_state, craft, events)
		var seconds := (Days102 if kind == "coast" else 1.0 / 30.0) if i else 0.003
		if not craft.advance(seconds, observer):
			return ""
		_record(hash_state, craft, events)
	return hash_state.finish().hex_encode()


static func catalog_trace() -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var ids := Catalog.all().keys()
	ids.sort()
	if ids.is_empty():
		return ""
	var pose := Transform3D(Basis.from_euler(Vector3(0.13, -0.01, 0.07)), Vector3.ZERO)
	var craft := Craft.new()
	var events := []
	var observer := func(message: String, at: float): events.append([message, at])
	for id in ids:
		# Reuse the craft and numeric ID to catch stale geometry after a swap.
		var part := {"id": 1, "parent": 0, "part_id": id, "transform": pose}
		if not craft.configure({"parts": [part]}, High):
			printerr("Cannot bind ", id)
			return ""
		craft.stage()
		for command in [["throttle", 0.67], ["analysis", 1.0], ["parachute", 1.0],
				["pitch", 0.11], ["roll", -0.12], ["yaw", 0.07]]:
			if not craft.command(command[0], command[1]):
				printerr("Cannot set ", command[0], " for ", id)
				return ""
		if not craft.advance(1.0 / 120.0, observer):
			printerr("Cannot advance ", id)
			return ""
		_record(digest, craft, events)
		var saved := craft.snapshot()
		if not craft.restore(saved) or var_to_bytes(saved) != var_to_bytes(craft.snapshot()):
			printerr("Cannot restore ", id)
			return ""
		_record(digest, craft, events)
	return digest.finish().hex_encode()


static func orbit_trace() -> bool:
	var craft := Craft.new()
	var pilot := Computer.new()
	if not craft.configure(Library.new().bench.resolved()) or not pilot.engage(craft, 150000.0):
		return false
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var events := []
	var observer := func(message: String, at: float): events.append([message, at])
	var stage := func():
		var before: int = craft.state.stage
		events.append(["Stage", before, craft.state.elapsed_s])
		for piece in craft.stage():
			events.append([piece.state, piece.snapshot()])
		return craft.state.stage != before
	_record(digest, craft, events)
	for second in 500:
		if not pilot.advance(craft, 1.0, observer, stage):
			return false
		_record(digest, craft, events)
		digest.update(var_to_bytes(pilot.snapshot()))
		if second in [71, 151, 219, 315]:
			var data := pilot.snapshot()
			if not craft.restore(craft.snapshot()) or not pilot.restore(data, craft):
				return false
			_record(digest, craft, events)
	if craft.state.phase != "orbit" or pilot.status != Computer.COMPLETE:
		return false
	print("TRACE orbit ", digest.finish().hex_encode())
	print("ORBIT ", JSON.stringify({"periapsis_m": craft.state.periapsis_m,
		"apoapsis_m": craft.state.apoapsis_m, "fuel_kg": craft.state.fuel_kg}, "", true, true))
	return true


static func _clock_us() -> float:
	if not _thread_time:
		return Time.get_ticks_usec()
	# Optional Linux scheduler accounting for this calling thread. Only the
	# runtime field is needed. No CPU identity or host details enter results.
	var clock := FileAccess.open("/proc/thread-self/schedstat", FileAccess.READ)
	if clock:
		var ns := clock.get_line().get_slice(" ", 0)
		if ns.is_valid_int():
			return float(ns.to_int()) / 1000.0
	return NAN


static func _measure(label: String, method: Callable, iterations: int) -> void:
	method.call()
	var start := _clock_us()
	for i in iterations:
		method.call()
	var delta := _clock_us() - start
	print("SECTION ", label, " ", "%.3f" % (delta / iterations), " us/call ", "thread" if _thread_time else "wall")


# Repeated read-only samples isolate expensive kernels without injecting clocks
# into the deterministic simulation. These timings are independent, not additive.
static func _profile(kind: String, craft: Craft, iterations: int) -> void:
	craft.advance(0.5)
	var s := craft.state
	var air := Orbit.sample(s)
	var axes := Airframe.axes(s.controls, s.angular_rps)
	var rows := craft._rows
	var mass := craft._mass
	var library = craft._library
	var prefix := kind + "/"
	# Run the same script in either revision, using that revision's hot path.
	var layout = craft.get("_layout")
	if layout:
		var model = Airframe
		_measure(prefix + "mass", func(): return layout.properties(), iterations)
		_measure(prefix + "aero", func(): return model.forces(layout.members, mass, s, air, axes, 0.0), iterations)
	else:
		_measure(prefix + "mass", func(): return Assembly.properties(rows), iterations)
		_measure(prefix + "aero", func(): return Airframe.evaluate(rows, mass, s, air, axes, 0.0), iterations)
	var wheels: Dictionary = layout.wheels if layout else rows
	_measure(prefix + "wheels", func(): return Wheels.drive(wheels, axes, 0.0), iterations)
	if layout:
		_measure(prefix + "feed", func(): return craft.call("_demand", air), iterations)
	else:
		_measure(prefix + "feed", func(): return Propulsion.demand(rows, s.controls, air, library), iterations)
	_measure(prefix + "turn", func():
		return Frames.turn(s.attitude_q, s.angular_rps, s.torque_nm, mass, 1.0 / 120.0), iterations)
	if kind in ["spire", "swift"]:
		# Contact replaces these top-level state fields. Repeat a single frozen
		# approach with identical geometry, forces and support on every call.
		var contact := s.duplicate()
		var solve := func():
			contact.position_m = s.position_m
			contact.velocity_mps = s.velocity_mps
			contact.angular_rps = s.angular_rps
			contact.contact_count = s.contact_count
			contact.impact_mps = s.impact_mps
			Contact.solve(contact, rows, mass, 1.0 / 120.0, craft._reach)
		_measure(prefix + "contact", solve, iterations)


static func _sample(kind: String, craft: Craft, frames: int) -> float:
	if not craft:
		return -1.0
	var tick: int = craft.state.tick
	var seconds := Days102 if kind == "coast" else 1.0 / 30.0
	var start := _clock_us()
	for i in frames:
		if not craft.advance(seconds):
			return -1.0
	var elapsed := _clock_us() - start
	if craft.state.tick - tick != roundi(seconds * 120.0) * frames:
		return -1.0
	return elapsed / frames


func _run(kind: String, mode: String, repeats: int) -> bool:
	var craft := specimen(kind)
	if not craft:
		return false
	if mode == "--trace":
		var digest := trace(kind, craft)
		print("TRACE ", kind, " ", digest)
		return digest.length() == 64
	if mode == "--profile":
		_profile(kind, craft, 150 * repeats)
		return true
	var values := []
	var frames := 90
	if _sample(kind, craft, 5) < 0:
		return false
	for i in repeats:
		var frame := _sample(kind, specimen(kind), frames)
		if not is_finite(frame) or frame <= 0.0:
			return false
		values.append(frame)
	values.sort()
	var median: float = 0.5 * (values[values.size() / 2] + values[(values.size() - 1) / 2])
	print("BENCH ", JSON.stringify({"case": kind, "clock": "thread" if _thread_time else "wall",
		"parts": craft.state.parts.size(),
		"ticks_per_frame": roundi(Days102 * 120.0) if kind == "coast" else 4,
		"frames": frames, "median_us_per_frame": median, "samples_us_per_frame": values}))
	return true


func _initialize() -> void:
	var mode := ""
	var repeats := 5
	for arg in OS.get_cmdline_user_args():
		if arg in ["--profile", "--trace", "--orbit"]:
			mode = arg
		elif arg == "--thread-time":
			_thread_time = true
		elif arg.is_valid_int() and int(arg) > 0:
			repeats = int(arg)
		else:
			printerr("Usage: godot --headless -s tools/bench_solver.gd -- [--profile | --trace | --orbit] [--thread-time] [samples]")
			quit(1)
			return
	if _thread_time and not is_finite(_clock_us()):
		printerr("The Linux current-thread clock is unavailable. Omit --thread-time for wall time.")
		quit(1)
		return
	if mode == "--orbit":
		quit(0 if orbit_trace() else 1)
		return
	for kind in Cases:
		if not _run(kind, mode, repeats):
			printerr("Cannot run solver workload ", kind)
			quit(1)
			return
	if mode == "--trace":
		var digest := catalog_trace()
		if digest.is_empty():
			quit(1)
			return
		print("TRACE catalog ", digest)
	quit(0)

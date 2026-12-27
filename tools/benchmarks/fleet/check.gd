extends SceneTree
## M57-02. Real launches and an uncommanded orbital rehearsal on the same clock.
const Workshop = preload("res://core/flightline/workshop.gd")
const Line = Workshop.Runway
const HZ := 120


func build(count: int) -> Workshop:
	var shop := Workshop.new()
	var line := shop.line
	while line.flights.size() < count:
		var i := line.flights.size()
		if i % 4 == 2 and count - i >= 2:
			if not line.rehearse() or line.berth_ids() != [i + 1, i + 2]:
				return null
		elif not shop.rollout():
			return null
		elif i % 4 == 0 and not (line.command("stage") and line.command("throttle", 1.0)):
			return null
	return shop


func same(a: Line, b: Line, count: int, tick: int, restored := false) -> bool:
	if a.flights.size() != count or b.flights.size() != count or a.clock_s != b.clock_s:
		printerr("Different roster or range clock at tick ", tick)
		return false
	if a.selected != 0 or b.selected != (0 if restored else count - 1) or a.focus != 0 or b.focus != 0:
		printerr("Unexpected selection at tick ", tick)
		return false
	for i in count:
		var left: Line.Flight = a.flights[i]
		var right: Line.Flight = b.flights[i]
		if left.id != i + 1 or right.id != left.id or left.bodies.size() != right.bodies.size() or left.bodies.is_empty():
			printerr("Different identities at tick ", tick, " flight ", i + 1)
			return false
		# Events address a body by its zero-based piece number within the launch.
		for piece in left.bodies.size():
			var s: Dictionary = left.bodies[piece].state
			var t: Dictionary = right.bodies[piece].state
			var where := "tick %d flight %d body %d" % [tick, left.id, piece]
			if s.hz != HZ or s.tick != tick or s.partial_tick != 0.0:
				printerr("Not solved at ", where)
				return false
			if s != t:
				for key in ["velocity_mps", "position_m", "burned_kg"] + s.keys():
					if not t.has(key) or s[key] != t[key]:
						printerr("DIVERGENCE ", where, " ", key, " ", s[key], " vs ", t.get(key))
						return false
				printerr("Unexpected field at ", where)
				return false
	# Include controller histories, events, launch records and the pair session.
	var first := a.snapshot()
	var second := b.snapshot()
	first.erase("selected")
	second.erase("selected")
	if first != second:
		printerr("Different range record at tick ", tick)
		return false
	return true


func witnesses(line: Line) -> bool:
	for i in line.flights.size():
		var craft: Line.Craft = line.flights[i].bodies[0]
		var s := craft.state
		if i % 4 == 0:
			if s.thrust_n <= 0 or s.burned_kg <= 0:
				return false
		elif i % 4 == 1 or (i % 4 == 2 and i + 1 == line.flights.size()):
			if s.phase != "pad" or s.burned_kg != 0:
				return false
		else:
			var pair := line.berthing(i + 1)
			if not pair or craft != (pair.primary if i % 4 == 2 else pair.target):
				return false
			if s.phase != "orbit" or s.thrust_n != 0 or s.burned_kg != 0:
				return false
	return true


func regression(negative: bool) -> bool:
	var a := build(4)
	var b := build(4)
	if not a or not b or not a.line.select(0) or not b.line.select(3) or not same(a.line, b.line, 4, 0):
		return false
	# A real command on the watched rocket must change its trajectory.
	if negative and not a.line.command("throttle", 0.5):
		return false
	for tick in [1, 2]:
		if not a.line.advance(1.0 / HZ) or not b.line.advance(1.0 / HZ):
			return false
		if not same(a.line, b.line, 4, tick) or not witnesses(a.line):
			return false
	return true


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and args != PackedStringArray(["--negative"]):
		printerr("Expected no arguments or --negative")
		quit(2)
		return
	var matched := regression(not args.is_empty())
	print("MATCH" if matched else "FAIL", " four flights · selections 1 and 4 · ticks 0–2")
	quit(0 if matched else 1)

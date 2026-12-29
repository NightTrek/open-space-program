extends RefCounted
## The primary defines shared contact samples. Both vehicles consume the
## same physical tick span. A different launch epoch changes the labels on
## the target clock and coast anchors, never the number of integrated steps.
const Craft = preload("res://core/rigid/craft.gd")
const Frames = preload("res://core/berthing/frames.gd")


static func _report(kind: String, age: float, observer: Callable, shift_s: float) -> void:
	observer.call(kind, maxf(0.0, age + shift_s))


static func follow(b: Craft, first: int, end: int, hz: int, offset_s: float,
		observer: Callable) -> bool:
	# After a partial pause the receiver's displayed tick may straddle a
	# different endpoint. Start every physical interval on the same grid
	# before the rigid solver timestamps a within-tick event. Only the
	# constant remainder of the launch offset belongs in the callback.
	var shift: float
	var last: int
	if hz == b.state.hz:
		var ticks := ceili(offset_s * hz)
		var label := first + ticks
		last = end + ticks
		if label < 0 or last < label:
			return false
		# This is an exact tick. Converting it to seconds and back can
		# round down across a boundary after several orbital periods.
		_relabel(b.state, label)
		b.state.partial_tick = 0.0
		b.state.elapsed_s = label / float(hz)
		shift = offset_s - ticks / float(hz)
	else:
		shift = first / float(hz) + offset_s - b.state.tick / float(b.state.hz)
	var report := _report.bind(observer, shift) if observer.is_valid() and shift else observer
	var original := b.reference
	Frames.offset(b, shift)
	var ok := b.advance_to_tick(last, 0.0, report) if hz == b.state.hz else b.advance((end - first) / float(hz), report)
	if b.reference != original:
		b.reference = original
	return ok and align(b, end, 0.0, hz, offset_s)


static func _shift(anchor: Dictionary, delta: int) -> void:
	if anchor:
		anchor.tick += delta
		if anchor.tick < 0:
			# A first sample can straddle the vehicle's launch. Its current
			# measured state is the next valid coast reference in that case.
			anchor.clear()


static func _relabel(s: Dictionary, whole: int) -> void:
	var delta: int = whole - s.tick
	if delta:
		_shift(s.coast, delta)
		_shift(s.analysis.passive, delta)
		if s.secured:
			s.anchor.tick += delta
			if s.anchor.tick < 0:
				s.anchor.tick = whole
				s.anchor.p = s.position_m
				s.anchor.q = s.attitude_q
		s.tick = whole


static func can_align(body: Craft, tick: int, phase: float, hz: int, offset_s: float) -> bool:
	return _align(body, tick, phase, hz, offset_s, false)


static func align(body: Craft, tick: int, phase: float, hz: int, offset_s: float) -> bool:
	return _align(body, tick, phase, hz, offset_s, true)


static func _align(body: Craft, tick: int, phase: float, hz: int, offset_s: float, apply: bool) -> bool:
	var s := body.state
	var whole := tick
	if hz == s.hz:
		var offset := offset_s * hz
		whole += floori(offset)
		phase += offset - floori(offset)
	else:
		var target: float = ((tick + phase) / hz + offset_s) * s.hz
		if not is_finite(target) or target >= 9223372036854775808.0:
			return false
		whole = floori(target)
		phase = target - whole
	if 1.0 - phase <= 1e-10:
		whole += 1
		phase = maxf(0.0, phase - 1.0)
	if whole < 0:
		return false
	if not apply:
		return true
	_relabel(s, whole)
	s.partial_tick = phase
	s.elapsed_s = (whole + phase) / float(s.hz)
	return true

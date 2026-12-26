extends RefCounted
## Compact measured quantities. Switch to a smaller SI unit or exponent
## before a nonzero diagnostic would round to zero.
const F = preload("res://core/rigid/frame.gd")


static func length(value: Variant) -> String:
	if not F.number(value):
		return "—"
	if absf(value) >= 1e10:
		return scientific(value) + " m"
	if absf(value) >= 1e7:
		return "%.3f Mm" % (value * 1e-6)
	if absf(value) >= 1000.0:
		return "%.3f km" % (value * 0.001)
	return _small(value, "m")


static func velocity(value: Variant) -> String:
	if not F.number(value):
		return "—"
	if absf(value) >= 1e6:
		return scientific(value) + " m/s"
	return _small(value, "m/s")


static func seconds(value: Variant) -> String:
	if not F.number(value):
		return "—"
	if absf(value) >= 1e8:
		return scientific(value) + " s"
	return _small(value, "s")


static func _small(value: float, unit: String) -> String:
	if value == 0.0:
		return "0 " + unit
	if absf(value) >= 0.1:
		return "%.3f " % value + unit
	if absf(value) >= 0.001:
		return "%.2f m" % (value * 1e3) + unit
	if absf(value) >= 1e-6:
		return "%.2f µ" % (value * 1e6) + unit
	if absf(value) >= 1e-9:
		return "%.2f n" % (value * 1e9) + unit
	return scientific(value) + " " + unit


static func scientific(value: float, digits := 2) -> String:
	if value == 0.0 or not is_finite(value):
		return str(value)
	# Godot's generic scientific formatter can round a tiny nonzero
	# diagnostic to zero. Scale the subnormal range before division.
	var exponent := floori(log(absf(value)) / log(10.0))
	var mantissa := value * 1e300 / pow(10.0, exponent + 300) if exponent < -308 else value / pow(10.0, exponent)
	if absf(String.num(mantissa, digits).to_float()) >= 10.0:
		mantissa *= 0.1
		exponent += 1
	return String.num(mantissa, digits) + "e" + str(exponent)

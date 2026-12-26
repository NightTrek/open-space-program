extends RefCounted
## Ideal simultaneous arrest of downward and horizontal velocity. This is
## a local constant-gravity, constant-acceleration instrument, not guidance.
## It assumes instant pointing and ignition, no drag and a level surface.


static func measure(gap_m: float, vertical_mps: float, horizontal_mps: float,
		gravity_mps2: float, thrust_mps2: float, available_mps: float) -> Dictionary:
	if not is_finite(gap_m) or not is_finite(vertical_mps):
		return {}
	for x in [horizontal_mps, gravity_mps2, thrust_mps2, available_mps]:
		if not is_finite(x) or x < 0:
			return {}
	var g := gravity_mps2
	var a := thrust_mps2
	var lateral := horizontal_mps
	var down := maxf(-vertical_mps, 0.0)
	var out := {"hover_fraction": g / a if a > 0 else null, "acceleration_mps2": a,
		"available_mps": available_mps, "duration_s": null, "required_mps": null, "reserve_mps": null,
		"height_m": null, "net_margin_m": null, "drift_m": null, "delay_s": null, "required_mps2": null}
	if down > 0 and gap_m > 0:
		var rate := down / (2.0 * gap_m)
		out.required_mps2 = sqrt(pow(g + down*rate, 2.0) + pow(lateral*rate, 2.0))
	if a <= g or vertical_mps > 0:
		return out
	# For thrust [−lateral/t, g + down/t] the shortest feasible t is
	# the positive root of (a²-g²)t² − 2g down t − (down²+lateral²) = 0.
	var surplus := (a - g) * (a + g)
	var t := (g*down + sqrt(a*a*down*down + surplus*lateral*lateral)) / surplus
	var height := 0.5 * down * t
	out.height_m = height
	out.net_margin_m = gap_m - height
	out.duration_s = t
	out.drift_m = 0.5 * lateral * t
	out.required_mps = a * t
	out.reserve_mps = available_mps - a * t
	if gap_m <= height:
		out.delay_s = 0.0
		return out
	# During the ballistic wait K = down² + 2g×gap is conserved. Solve
	# 4a²h² + 2g lateral² h − K(K + lateral²) = 0 for ignition height h.
	# Rationalized roots avoid subtraction near the contact or hover limits.
	var k := down*down + 2.0*g*gap_m
	if k > 0.0:
		var c := k * (k + lateral*lateral)
		var b := g * lateral * lateral
		var distance := maxf(0.0, gap_m - c / (b + sqrt(b*b + 4.0*a*a*c)))
		out.delay_s = 2.0 * distance / (down + sqrt(down*down + 2.0*g*distance)) if distance > 0 else 0.0
	return out

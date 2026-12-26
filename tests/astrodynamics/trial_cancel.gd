extends SceneTree
## Off-axis momentum prevents analytical attitude drift. A worker must
## be able to abandon this numerical wait while leaving the source intact.
const Trial = preload("res://core/astrodynamics/trial.gd")
const Craft = Trial.Craft
const F = Trial.F
const R := 1800000.0
const MU := 2.4e13
var count := 0
var failed := 0
var polls := 0


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	count += 1
	failed += int(not ok)
	print("CASE ", JSON.stringify({"id": "TRIAL." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": 0.0}))


func vehicle(id: String) -> Craft:
	var parts := []
	for pair in [["pod", 0.0], ["carousel", -1.25], ["flask", -2.25], ["wren", -3.60]]:
		parts.append({"id": parts.size() + 1, "parent": parts.size(), "part_id": pair[0],
			"transform": Transform3D(Basis.IDENTITY, Vector3(0, pair[1], 0)), "fill": 1.0})
	var initial := {"position_m": [0.0, R, 0.0], "velocity_mps": [0.0, 0.0, -sqrt(MU / R)],
		"angular_rps": [0.003, 0.001, -0.002], "attitude_q": F.spin(F.IDENTITY, [-1.0, 0.0, 0.0], PI / 2.0)}
	var actor := Craft.new()
	check(id + ".configure", actor.configure({"name": "Pendulum", "parts": parts}, initial), true)
	actor.stage()
	return actor


func stop() -> bool:
	polls += 1
	return polls >= 4


func inbound(node: Dictionary) -> void:
	var actor := vehicle("entry")
	var raw := actor.snapshot()
	var radius: float = actor.state.environment.radius_m + Trial.Coast.ATMOSPHERE_M + 200.0
	raw.position_m = [0.0, radius, 0.0]
	raw.velocity_mps = [0.0, -200.0, -sqrt(MU / radius)]
	check("entry.restore", actor.restore(raw), true)
	check("entry.vacuum", actor.state.density_kg_m3, 0.0)
	var projection := Trial.Coast.new()
	check("entry.crosses", projection.read(actor.state) and projection.events.ENTRY.time_s < 2.0, true)
	polls = 0
	var halted := Trial.ignite(actor, node, 15.0, stop)
	check("entry.cancel", halted.get("reason"), "Cancelled")
	check("entry.poll", polls, 4)
	check("entry.intact", actor.snapshot() == raw, true)


func _initialize() -> void:
	var actor := vehicle("wheel")
	var s := actor.state
	var lead := Trial.Queue.Pilot.lead(s, Trial.Drive.read(actor))
	var node := {"epoch_s": lead + 25.0, "forward_mps": 1.0, "outward_mps": 0.0, "normal_mps": 0.0}
	# A free, symmetric stage skips the entire coast in one request.
	var direct := Trial.ignite(actor, node, 15.0, stop)
	check("coast.fast", polls < 4 and direct.get("reason") != "Cancelled", true)
	polls = 0
	# Simulate a known incoming entry age beyond a change of primary.
	# The initial orbit alone does not reveal the numerical handoff.
	var incoming := Trial.ignite(actor, node, 15.0, stop, 5.0)
	check("coast.incoming", incoming.get("reason"), "Cancelled")
	check("wheel.store", actor.command("pitch", 0.2) and actor.advance(0.103), true)
	Trial.Drive.neutral(actor)
	check("wheel.loaded", F.norm(s.wheel_nms) > 0.0, true)
	check("wheel.numerical", F.free_turn(s.attitude_q, s.angular_rps, s.inertia_kg_m2, s.wheel_nms, 1.0), [])
	var source := actor.snapshot()
	polls = 0
	var halted := Trial.ignite(actor, node, 15.0, stop)
	check("wheel.cancel", halted.get("reason"), "Cancelled")
	check("wheel.poll", polls, 4)
	check("wheel.intact", actor.snapshot() == source, true)
	# A callable that stays active must leave guidance commands, the
	# cutoff tick, fuel accounting and the physical orientation unchanged.
	var deadline: float = node.epoch_s + 20.0
	var plain := Trial.ignite(actor, node, deadline, Callable())
	var polled := Trial.ignite(actor, node, deadline, func(): return false)
	check("complete.plain", plain.ok, true)
	check("complete.polled", polled.ok, true)
	if plain.ok and polled.ok:
		check("complete.history", plain.record == polled.record, true)
		check("complete.trace", plain.trace == polled.trace, true)
		check("complete.cutoff", plain.cutoff.snapshot() == polled.cutoff.snapshot(), true)
	check("complete.intact", actor.snapshot() == source, true)
	inbound(node)
	print("DONE ", count)
	quit(1 if failed else 0)

extends "res://tests/relaunch/authority.gd"
## Readout geometry and energy are verified independently. Accounting
## includes spent propellant that left with an already separated stage.
const Launch = preload("res://core/autopilot/readings.gd")


func _initialize() -> void:
	var ship := surface(0.0, 0.0, [-0.0004, 0.0, 0.0], 120, 0.2, 805.5)
	ship.stage()
	ship.command("secure")
	var s := ship.state
	var initial := ship.snapshot()
	var east := Launch.sample(ship, [ship], {}, 120000.0, 90.0)
	check("read.world", east.primary, "skein")
	check("read.airless", east.airless, true)
	check("read.authority", east.drive.thrust_n, 105000.0, 1e-8)
	check("read.attached", east.track.horizontal_mps, 0.0, 1e-12)
	check("read.geography", absf(east.track.lon_rad), 0.0, 1e-12)
	var mu := 1.35e11
	var r := F.norm(s.position_m)
	var goal := 420000.0
	var speed := sqrt(mu/goal)
	var a := 0.5*(r+goal)
	var outgoing := sqrt(mu*(2.0/r-1.0/a))
	var incoming := sqrt(mu*(2.0/goal-1.0/a))
	check("read.energy", east.energy_j_kg, -mu/r+0.5*pow(0.0004*r, 2.0), 1e-8)
	check("read.goal", east.plan.energy_j_kg, -mu/(2.0*goal), 1e-8)
	check("read.orbit", east.plan.circular_mps, speed, 1e-9)
	check("read.ideal", east.plan.ideal_mps, outgoing-0.0004*r+speed-incoming, 1e-9)
	check("read.period", east.plan.period_s, TAU*goal/speed, 1e-9)
	var west := Launch.sample(ship, [ship], {}, 120000.0, 270.0)
	check("read.counter", west.plan.ideal_mps-east.plan.ideal_mps, 0.0008*r, 1e-9)
	check("read.invalid", Launch.sample(ship, [ship], {}, -1.0, 0.0).plan, {})
	check("read.no_heading", Launch.sample(ship, [ship], {}, 1000.0, NAN).plan, {})
	check("read.detached", ship.snapshot() == initial, true)
	var pilot := Computer.new()
	check("read.arm", pilot.engage(ship, 45000.0, 45.0), true)
	var expected: Array = pilot.state.normal
	check("read.working", pilot.advance(ship, 2.0), true)
	var feedback := Launch.sample(ship, [ship], pilot.state, 250000.0, 235.0)
	check("read.locked", feedback.plan.normal, expected)
	check("read.target", feedback.plan.target_m, 45000.0)
	check("read.plane", feedback.plan.inclination_deg, 45.0, 1e-9)
	check("read.burn", feedback.spent_kg, 1140.0 - ship.state.fuel_kg, 1e-9)
	var w := Workshop.new()
	w.rollout()
	var line = w.line
	var fuel: float = line.active().state.fuel_kg
	line.command("stage")
	line.command("throttle", 1.0)
	line.advance(2.0)
	line.command("cut")
	line.command("stage")
	var result := Launch.sample(line.active(), line.pieces(), {}, 150000.0, 90.0)
	check("read.separated", line.pieces().size(), 2)
	var remaining: float = line.active().state.fuel_kg + line.pieces()[1].state.fuel_kg
	check("read.released", result.spent_kg, fuel - remaining, 1e-7)
	check("read.debit", result.spent_kg > line.active().state.burned_kg, true)
	check("read.gas", result.airless, false)
	finish()

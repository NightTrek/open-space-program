extends "res://tests/air_service.gd"


func _initialize() -> void:
	var f := Fleet.new()
	var id := "flight-1"
	f.add(f.draft)
	var base: int = f.exchange.state.ports.cairn.energy_j
	check("already_full", f.telemetry("recharge", []).ok, false)
	f.advance(550.0)
	check("eclipse", f.network.state.nodes[id].charge_j, 0.0)
	check("too_little_power", f.study("record", ["wind"]).ok, false)
	var receipt: Dictionary = f.telemetry("recharge", [])
	check("shore", receipt.ok, true)
	if not receipt.ok:
		quit(1)
		return
	check("transfer", receipt.joules, 36000)
	check("current", f.network.state.nodes[id].charge_j, 36000.0)
	check("stock", f.exchange.state.ports.cairn.energy_j, base - 36000)
	check("online", f.study("record", ["wind"]).ok, true)
	check("charged_save", f.restore(disk(f.snapshot())), true)
	check("no_duplicate", f.telemetry("recharge", []).ok, false)
	f.advance(0.015)
	check("fraction", f.telemetry("recharge", []).joules, 1)
	check("remainder", f.network.state.nodes[id].charge_j, 35999.5)
	check("conservation", f.exchange.state.ports.cairn.energy_j, base - 36001)
	check("no_double_use", f.trade("shore", [id, "cairn", 1]).ok, false)
	var fake := f.snapshot()
	fake.network.nodes[id].shore_j -= 1
	fake.network.nodes[id].initial_j += 1
	reject("invented_power", f, fake)
	fake = f.snapshot()
	fake.exchange.commands.pop_back()
	reject("missing_power", f, fake)
	check("launch", f.command("launch"), true)
	f.advance(10)
	check("out_of_reach", f.telemetry("recharge", []).ok, false)
	check("still_charged", f.exchange.state.ports.cairn.energy_j, base - 36001)
	check("aloft", f.restore(disk(f.snapshot())), true)
	f.add(f.draft)
	f.advance(860)
	f.telemetry("battery", [1e6])
	check("shore_partial", f.telemetry("recharge", []).joules, base - 36001)
	check("empty", f.exchange.state.ports.cairn.energy_j, 0)
	check("out", f.telemetry("recharge", []).ok, false)
	check("power_restore", f.restore(disk(f.snapshot())), true)
	print("DONE ", count)
	quit(1 if failed else 0)

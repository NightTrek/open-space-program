extends RefCounted
## Convert the selected control station to one short caption. No pilot
## records or references to a live body escape into presentation state.


static func read(line) -> Dictionary:
	var owner: String = line.control_owner()
	var label := "Manual control"
	match owner:
		"detached": label = "Detached stage"
		"berthing": label = "Docking control"
		"locked": label = "Docked"
		"ascent": label = line.computer().status
		"burn": label = "Burn   /   " + line.burns().status
		"aircraft": label = "Pilot   /   " + line.aircraft().status
		"attitude":
			var steering = line.attitude()
			label = "Track flight %02d" % steering.target_id if steering.target_id else "Aim   /   " + steering.mode.capitalize()
	return {"id": owner, "label": label, "can_steer": owner not in ["detached", "locked"],
		"assisted": owner in ["attitude", "aircraft", "ascent", "burn", "berthing"]}

extends RefCounted
## Which sections existed in each historical campaign, and how to reconstruct
## custody when the original writer predates a port, a station or a market.
const Airwing = preload("res://core/program/airwing.gd")
const Exchange = preload("res://core/trade/exchange.gd")
const Manifest = preload("res://core/program/manifest.gd")
const Vehicle = preload("res://core/flight/vehicle.gd")

enum Era { INVALID, LAUNCH, MARKET, EXPEDITIONS, AIRLIFT, OPERATIONS, CAMPAIGN }
const VERSIONS := ["", "vela-fleet/1", "vela-fleet/2", "vela-fleet/3",
	"vela-fleet/4", "vela-fleet/5", "vela-fleet/6"]
const INTRODUCED := {
	Era.MARKET: ["exchange", "loom", "approaches", "targets", "maneuvers"],
	Era.EXPEDITIONS: ["sorties", "site"],
	Era.AIRLIFT: ["air", "network"],
	Era.OPERATIONS: ["crew", "research", "services"],
	Era.CAMPAIGN: ["campaign"],
}


static func generation(raw: Dictionary) -> int:
	if not raw.get("schema") is String:
		return Era.INVALID
	var version := VERSIONS.find(raw.schema)
	if version <= Era.INVALID:
		return Era.INVALID
	# A broken version tag cannot turn an existing market into a fresh one.
	for introduced in INTRODUCED:
		if version < introduced:
			for field in INTRODUCED[introduced]:
				if raw.has(field):
					return Era.INVALID
	return version


static func station(raw: Variant, body: Vehicle, epoch_s: float) -> bool:
	if not raw is Dictionary or not raw.get("design") is Dictionary:
		return false
	var design: Dictionary = raw.design
	if not design.get("name") is String or design.name != "Loom":
		return false
	if not design.get("station_id") is String or design.station_id != "loom":
		return false
	if not design.get("stages") is Array or not design.stages.is_empty() or not body.restore(raw):
		return false
	if body.state.phase in Vehicle.TERMINAL or body.state.phase == "pad":
		return false
	return absf(body.state.elapsed_s - epoch_s) < Vehicle.DT


static func restore_ports(raw: Dictionary, era: int, loom: Vehicle, market: Exchange,
		air: Airwing, crew: Manifest) -> bool:
	var epoch_s: float = raw.clock_s
	if era == Era.LAUNCH:
		# The fresh fleet already has the default exchange, airfields and Loom.
		loom.advance(epoch_s)
		market.advance_to(floori(epoch_s))
		return true
	if not station(raw.get("loom"), loom, epoch_s):
		return false
	var ledger: Variant = raw.get("exchange")
	if era < Era.AIRLIFT:
		ledger = Airwing.upgrade(ledger)
	if not market.restore(ledger) or market.state.clock_s != floori(epoch_s):
		return false
	if not market.state.ports.has_all(Airwing.DESTINATIONS.keys()):
		return false
	if era >= Era.AIRLIFT and not air.restore(raw.get("air"), market, epoch_s, crew):
		return false
	if market.state.pods.size() != raw.ships.size() + air.models.size():
		return false
	return loom.state.mass_kg == 100000.0 + market.port_mass_g("loom") * 0.001 + crew.supported_kg("loom")

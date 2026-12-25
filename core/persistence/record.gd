extends RefCounted
## Validate the common fleet envelope before constructing the domain objects.
## The source tree belongs to the caller. Only detached data may outlive read().
const Migration = preload("res://core/persistence/migration.gd")
const Vehicle = preload("res://core/flight/vehicle.gd")
const Yard = preload("res://core/yard/yard.gd")
const Expedition = preload("res://core/surface/expedition.gd")
const SCHEMA := Migration.VERSIONS[Migration.Era.CAMPAIGN]

var source: Dictionary
var era: int
var count: int
var epoch_s: float
var clock_error: float
var site: Dictionary


static func write(host: RefCounted) -> Dictionary:
	var vehicles := []
	for ship in host.ships:
		vehicles.append(ship.state.duplicate(true))
	return {"schema": SCHEMA, "clock_s": host.clock_s, "clock_error": host._clock_error,
		"draft": host.draft.duplicate(true), "crew": host.crew.snapshot(), "research": host.research.snapshot(),
		"services": host.services.snapshot(), "campaign": host.campaign.snapshot(),
		"air": host.air.snapshot(), "network": host.network.snapshot(),
		"site": host.site.duplicate(true), "sorties": host.sorties.map(func(local): return local.snapshot()),
		"plans": host.plans.duplicate(true), "selected": host.selected, "ships": vehicles,
		"logbook": host.logbook.duplicate(true), "loom": host.loom.state.duplicate(true),
		"targets": host.targets.duplicate(), "exchange": host.exchange.snapshot(),
		"approaches": host.approaches.map(func(controller): return controller.snapshot()),
		"maneuvers": host.maneuvers.map(func(plan): return plan.snapshot())}


static func integer(x: Variant) -> bool:
	return (x is int or x is float) and is_finite(x) and int(x) == x


static func nonnegative(x: Variant) -> bool:
	return (x is int or x is float) and is_finite(x) and x >= 0.0


static func epoch(x: Variant) -> bool:
	# The lab, market and vehicles all require representable signed tick counters.
	return nonnegative(x) and x * float(Vehicle.HZ) < 9223372036854775808.0


func read(raw: Variant) -> bool:
	if not raw is Dictionary:
		return false
	era = Migration.generation(raw)
	if era == Migration.Era.INVALID:
		return false
	if not Yard.valid(raw.get("draft")) or not Vehicle.new().configure(raw.draft):
		return false
	if not raw.get("ships") is Array or not raw.get("logbook") is Array:
		return false
	if not integer(raw.get("selected")) or not epoch(raw.get("clock_s")):
		return false
	count = raw.ships.size()
	if raw.selected >= count or raw.selected < (-1 if count == 0 else 0):
		return false
	var columns := ["plans"]
	if era >= Migration.Era.MARKET:
		columns.append_array(["targets", "maneuvers", "approaches"])
	if era >= Migration.Era.EXPEDITIONS:
		columns.append("sorties")
	for field in columns:
		if not raw.get(field) is Array or raw[field].size() != count:
			return false
	var carry: Variant = raw.get("clock_error", 0.0)
	# At most one ULP of roundoff from a single IEEE-754 addition.
	if not (carry is float or carry is int) or not is_finite(carry):
		return false
	epoch_s = raw.clock_s
	if absf(carry) > epoch_s * 2.220446049250313e-16:
		return false
	clock_error = carry
	for event in raw.logbook:
		if not event is Dictionary or not integer(event.get("ship")) or not nonnegative(event.get("time")):
			return false
		if event.ship < 0 or event.ship >= count or event.time > epoch_s or not event.get("event") is String:
			return false
	if era >= Migration.Era.EXPEDITIONS:
		if not Expedition.Schema.valid_site(raw.get("site")):
			return false
		for observation in raw.site.surveys:
			if observation.tick * Expedition.DT > epoch_s + Expedition.DT:
				return false
		site = raw.site.duplicate(true)
	else:
		site = Expedition.new().site_snapshot()
	source = raw
	return true

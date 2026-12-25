extends RefCounted
## Only this boundary constructs a candidate program. The live fleet is never
## passed to a reader or to the domain callbacks that reconcile a candidate.
const Record = preload("res://core/persistence/record.gd")
const Migration = preload("res://core/persistence/migration.gd")
const Carriers = preload("res://core/persistence/carriers.gd")
const Telemetry = preload("res://core/program/telemetry.gd")


static func read(raw: Variant, fleet_type: Script) -> RefCounted:
	var record := Record.new()
	if not record.read(raw):
		return null
	var stage: RefCounted = fleet_type.new()
	stage.clock_s = record.epoch_s
	stage._clock_error = record.clock_error
	stage.draft = raw.draft.duplicate(true)
	stage.plans = raw.plans.duplicate(true)
	stage.logbook = raw.logbook.duplicate(true)
	stage.selected = int(raw.selected)
	stage.site = record.site

	# The roster gives aircraft, station and landers their carried mass.
	# Its physical locations are checked again once all hatches exist.
	if record.era >= Migration.Era.OPERATIONS and not stage.crew.restore(raw.get("crew")):
		return null
	if not Migration.restore_ports(raw, record.era, stage.loom, stage.exchange, stage.air, stage.crew):
		return null
	if not _carriers(record, stage):
		return null
	# Drop the constructor's initial radio contact before importing history.
	stage.network = Telemetry.new()
	var with_radio := record.era >= Migration.Era.AIRLIFT
	if not stage.network.import_fleet(raw.get("network"), with_radio, stage.ships, stage.clock_s, stage.site):
		return null
	if not stage.network.balanced(stage.exchange) or not _operations(record, stage):
		return null
	stage.network.refresh(stage)
	return stage


static func _carriers(record: Record, stage: RefCounted) -> bool:
	var group := Carriers.new()
	for i in record.count:
		var tag: String = stage.pod_tag(i)
		if not group.append(record, tag, stage.exchange, stage.crew, stage.LOOM):
			return false
		if record.era == Migration.Era.LAUNCH:
			# Preserve the legacy receipt order. Locate each migrated pod
			# immediately after commissioning it, before the next bind.
			var port: String = stage.free_port(group.ships[i])
			if port != "cairn" and not stage.exchange.locate("migration/" + tag, tag, port).ok:
				return false
	if not group.balanced(record.site) or not group.link(record, stage.loom, stage.LOOM):
		return false
	stage.ships = group.ships
	stage.sorties = group.sorties
	stage.maneuvers = group.maneuvers
	stage.targets = group.targets
	stage.approaches = group.approaches
	for i in record.count:
		if stage.exchange.state.pods[stage.pod_tag(i)].port != stage.port(i):
			return false
	return true


static func _operations(record: Record, stage: RefCounted) -> bool:
	var raw := record.source
	var layout: Dictionary = stage.context()
	if record.era < Migration.Era.OPERATIONS:
		return stage.crew.sync(layout) and stage.services.sync(stage)
	if not stage.crew.restore(raw.crew, layout) or not stage.services.restore(raw.get("services"), stage):
		return false
	if not stage.research.restore(raw.get("research"), stage.network, stage.site,
			stage.sorties, stage.ships, stage.clock_s):
		return false
	if record.era < Migration.Era.CAMPAIGN:
		return true
	return stage.campaign.restore(raw.get("campaign"), {"clock_s": stage.clock_s,
		"ships": stage.ships, "plans": stage.plans, "sorties": stage.sorties,
		"logbook": stage.logbook, "exchange": stage.exchange})

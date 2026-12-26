extends RefCounted
## Original separate-feed hardware for Vela. These are adjustable game ratings.
const F := preload("res://core/parts/factory.gd")
const COLORS := {"ethanol": "ffbf70", "propane": "91ebbc", "oxygen": "6dc3ff", "nitrous": "c1a0ff",
	"hydrogen": "5de8eb", "methane": "f59eb3"}
const ALIASES := {"ethanol": "etoh alcohol", "oxygen": "lox", "propane": "c3h8", "nitrous": "n2o",
	"hydrogen": "lh2 lh₂ cryogenic", "methane": "ch4 ch₄ lch4 lch₄ cryogenic"}


static func populate(book: F) -> void:
	# Mount cm, length m, dry kg, vacuum N, exhaust m/s, deck pressure loss,
	# gimbal degrees and spool time s. Part-load losses differ by family.
	motors(book, "Bellvine", "ethanol_nitrous", "pressure fed", 0.045, [
		[125, 1.17, 119.0, 56100.0, 2550.0, 0.065, 9.0, 0.075],
		[160, 1.45, 215.0, 112200.0, 2550.0, 0.058, 7.5, 0.105]
	])
	motors(book, "Cinderleaf", "ethanol_oxygen", "electric pump", 0.095, [
		[125, 1.39, 148.0, 75000.0, 3000.0, 0.090, 6.5, 0.16],
		[160, 1.69, 255.0, 157500.0, 3150.0, 0.085, 6.0, 0.24],
		[225, 2.12, 515.0, 322000.0, 3220.0, 0.072, 5.0, 0.32]
	])
	motors(book, "Highwind", "propane_oxygen", "staged combustion", 0.18, [
		[125, 1.76, 163.0, 81600.0, 3400.0, 0.196, 8.0, 0.32],
		[160, 2.26, 304.0, 168000.0, 3500.0, 0.153, 7.0, 0.46],
		[225, 2.91, 660.0, 352000.0, 3520.0, 0.145, 6.5, 0.635]
	])
	# One independently adjustable store per part. Matching diameter pairs
	# carry one complete load for their model at 100% fill.
	tanks(book, "ethanol", "Ethanol", "aluminum", [
		[125, 0.90, 43.0, 400.0], [160, 1.42, 87.0, 1200.0], [225, 2.11, 219.0, 4000.0]
	])
	tanks(book, "propane", "Propane", "stainless steel", [
		[125, 0.81, 52.0, 200.0], [160, 1.26, 93.0, 600.0], [225, 1.94, 247.0, 2000.0]
	])
	tanks(book, "oxygen", "Oxygen", "lithium alloy", [
		[125, 0.98, 56.0, 600.0], [160, 1.53, 117.0, 1800.0], [225, 2.32, 309.0, 6000.0]
	])
	tanks(book, "nitrous", "Nitrous oxide", "stainless steel", [
		[125, 2.55, 183.0, 1800.0], [160, 4.41, 519.0, 5400.0]
	])
	for size in [125, 160, 225]:
		var diameter: float = size * 0.01
		book.add("flume_%d" % size, "Flume %d" % size, "Separation", "Crossfeed release", "decoupler",
			F.axial(diameter, 0.14 + 0.12 * diameter), 9.0 + 15.0 * diameter * diameter, "titanium",
			{"release_ns": 70.0 + 113.0 * diameter * diameter, "crossfeed": true})


static func motors(book: F, family: String, prop: String, cycle: String, loss: float, rows: Array,
		service := "") -> void:
	var fractions := F.Mixtures.components(prop, 1.0)
	for r in rows:
		var id := "%s_%d" % [family.to_lower(), r[0]]
		var p := book.add(id, "%s %d" % [family, r[0]], "Engines", family, "engine",
			F.axial(r[0] * 0.01, r[1]), r[2], "nickel alloy", {"cycle": cycle}, prop, 0.0, 0.083)
		F.motor(p, "rocket", r[3], r[4], r[5], r[6], r[7])
		if service:
			p.specs.service = service
		p.engine.feeds = fractions
		p.engine.part_load_loss = loss
		p.accent = Color(COLORS[fractions.keys()[0]])


static func tanks(book: F, species: String, label: String, material: String, rows: Array,
		insulation_m := 0.0) -> void:
	var role: String = F.PROPELLANTS[species].role
	for r in rows:
		var specs := {"crossfeed": true}
		if insulation_m > 0.0:
			specs.insulation_m = insulation_m
		var p := book.add("%s_%d" % [species, r[0]], "%s %d" % [label, r[0]],
			"Tanks", "Separate " + role, "tank", F.axial(r[0] * 0.01, r[1]), r[2], material,
			specs, species, r[3], 0.053)
		p.accent = Color(COLORS[species])

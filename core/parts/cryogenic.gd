extends RefCounted
## Mission-scale examples. Both families share the same oxygen outlets and
## capacities. Each row is a game rating, independent of the pilot's mission.
const Paired := preload("res://core/parts/paired.gd")


static func populate(book: Paired.F) -> void:
	# Mount cm, length m, dry kg, vacuum N, exhaust m/s, deck pressure loss,
	# gimbal degrees and spool time s. The family loss applies at part load.
	Paired.motors(book, "Sundew", "hydrogen_oxygen", "closed expander", 0.128, [
		[125, 1.95, 116.0, 39960.0, 4440.0, 0.362, 11.0, 0.16],
		[160, 2.44, 219.0, 80550.0, 4475.0, 0.371, 10.0, 0.23],
		[225, 3.17, 432.0, 180000.0, 4500.0, 0.380, 9.0, 0.30],
		[320, 4.23, 975.0, 543600.0, 4530.0, 0.394, 7.5, 0.42],
		[480, 5.84, 2320.0, 1638000.0, 4550.0, 0.412, 6.5, 0.57]
	], "Upper stage")
	Paired.motors(book, "Juniper", "methane_oxygen", "split flow", 0.068, [
		[125, 1.46, 148.0, 95040.0, 3520.0, 0.107, 9.0, 0.13],
		[160, 1.94, 287.0, 188150.0, 3550.0, 0.102, 8.5, 0.20],
		[225, 2.47, 547.0, 411700.0, 3580.0, 0.097, 8.0, 0.28],
		[320, 3.22, 1110.0, 864000.0, 3600.0, 0.093, 7.5, 0.39],
		[480, 4.37, 3210.0, 2896000.0, 3620.0, 0.086, 6.0, 0.49]
	], "Launch and transfer")
	# Mount cm, length m, dry kg, capacity kg. These insulated stores hold a
	# single species. The first three oxygen tanks already exist in Paired.
	Paired.tanks(book, "hydrogen", "Hydrogen", "aluminum", [
		[125, 1.98, 71.0, 100.0], [160, 3.18, 147.0, 300.0],
		[225, 4.98, 364.0, 1000.0], [320, 8.34, 965.0, 3600.0], [480, 12.96, 2630.0, 12000.0]
	], 0.062)
	Paired.tanks(book, "methane", "Methane", "stainless steel", [
		[125, 0.78, 42.0, 187.5], [160, 1.29, 68.0, 562.5],
		[225, 1.94, 152.0, 1875.0], [320, 3.31, 430.0, 6750.0], [480, 4.96, 1210.0, 22500.0]
	], 0.027)
	Paired.tanks(book, "oxygen", "Oxygen", "lithium alloy", [
		[320, 3.59, 883.0, 21600.0], [480, 5.28, 2500.0, 72000.0]
	], 0.023)

extends RefCounted
## Physical definitions shared by the draft editor and the attachment graph.

const ENGINES := {
	"wren": {"name": "Wren", "kg": 120, "thrust_n": 39000, "exhaust_mps": 3650},
	"kite": {"name": "Kite", "kg": 280, "thrust_n": 105000, "exhaust_mps": 3500},
	"towline": {"name": "Towline", "kg": 1200, "thrust_n": 480000, "exhaust_mps": 3200},
	"anchor": {"name": "Anchor", "kg": 1850, "thrust_n": 760000, "exhaust_mps": 3000},
}
const TANKS := {
	"flask": {"name": "Flask", "kg": 180, "fuel_kg": 1800, "area_m2": 2},
	"drum": {"name": "Drum", "kg": 520, "fuel_kg": 5700, "area_m2": 4},
	"cask": {"name": "Cask", "kg": 1800, "fuel_kg": 20000, "area_m2": 8},
	"cistern": {"name": "Cistern", "kg": 2700, "fuel_kg": 30000, "area_m2": 10},
}

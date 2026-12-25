extends RefCounted
## Physical constants and circular ephemeris data shared by routes, craft
## propagation and passive bodies. Distances are metres, mu is m³/s².

const ALL := {
	"star": {"mu": 1.6e18, "radius_m": 2.4e8, "orbit_m": 0.0, "phase": 0.0, "parent": ""},
	"vela": {"mu": 2.4e13, "radius_m": 1600000.0, "orbit_m": 2.0e10, "phase": 0.0, "parent": "star"},
	"skein": {"mu": 1.35e11, "radius_m": 300000.0, "orbit_m": 6800000.0, "phase": 1.5, "parent": "vela"},
	"orra": {"mu": 7.0e11, "radius_m": 650000.0, "orbit_m": 2.5e10, "phase": 0.76, "parent": "star"},
}

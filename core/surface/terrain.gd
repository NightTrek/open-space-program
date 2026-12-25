extends RefCounted
## Skein / Brine Cut, revision 1. Local tangent metres: east +X, south +Z, up +Y.
## Contact always evaluates the same analytic field, independent of render detail.

const SEED := 714231
const ID := "brine-cut/1"
const OUTCROPS := [
	{"id": "lace", "name": "Lace salt", "x": 2.45, "z": 1.30, "kg": 0.8, "width": 0.34},
	{"id": "glass", "name": "Frost glass", "x": -10.0, "z": -36.0, "kg": 1.2, "width": 0.97},
	{"id": "oxide", "name": "Amber vein", "x": 34.0, "z": -62.0, "kg": 1.6, "width": 1.14},
	{"id": "ice", "name": "Blue ice", "x": -21.0, "z": 92.0, "kg": 2.4, "width": 1.50},
]

var _rock := FastNoiseLite.new()


func _init() -> void:
	_rock.seed = SEED
	_rock.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_rock.fractal_octaves = 5
	_rock.fractal_gain = 0.53
	_rock.frequency = 0.022


func height(x: float, z: float) -> float:
	var rock := _rock.get_noise_2d(x, z)
	var river := x - 19.0 * sin(z * 0.019) - 6.0 * sin(z * 0.041)
	var edge := absf(river) + rock * 13.0 + 5.0 * sin(z * 0.049) - 43.0
	var terrace := 8.0 * smoothstep(0, 5, edge) + 10.0 * smoothstep(10, 23, edge)
	terrace += 18.0 * smoothstep(30, 48, edge) + 8.0 * smoothstep(60, 67, edge)
	var ridge := smoothstep(-6.0, 24.0, edge)
	var relief := 0.8 * cos(x * 0.14 - z * 0.035) + 1.2 * sin(z * 0.090) + 2.55 * rock
	var pass_width := absf(x - z * 0.22) / (1.0 + absf(z))
	var canyon := 0.16 + 0.64 * smoothstep(0.24, 0.67, pass_width)
	var mountains := smoothstep(110, 340, absf(river) + absf(z) * 0.76)
	var peaks := absf(_rock.get_noise_2d(z * 0.22, x * 0.22))
	var wall := terrace + ridge * rock * 18.0 + mountains * (19.0 + 84.0 * peaks + rock * 13.0)
	return wall * canyon + relief * smoothstep(3, 35, absf(x) + absf(z))


func gradient(x: float, z: float) -> Vector2:
	# Slope over a one metre footprint.
	return Vector2(height(x + 0.5, z) - height(x - 0.5, z), height(x, z + 0.5) - height(x, z - 0.5))


func slope_deg(x: float, z: float) -> float:
	return rad_to_deg(atan(gradient(x, z).length()))

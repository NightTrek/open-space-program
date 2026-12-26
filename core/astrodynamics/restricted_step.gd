extends RefCounted
## One Dormand–Prince 5(4) step on the six Encke correction components.
## The embedded difference is local. The caller advances a second mesh
## from its own prior state to measure accumulated numerical divergence.
const Field = preload("res://core/astrodynamics/restricted_field.gd")
const F = Field.F
const C := [0.0, 0.2, 0.3, 0.8, 8.0/9, 1.0, 1.0]
const A := [[], [0.2], [3.0/40, 9.0/40], [44.0/45, -56.0/15, 32.0/9],
	[19372.0/6561, -25360.0/2187, 64448.0/6561, -212.0/729],
	[9017.0/3168, -355.0/33, 46732.0/5247, 49.0/176, -5103.0/18656],
	[35.0/384, 0.0, 500.0/1113, 125.0/192, -2187.0/6784, 11.0/84]]
const E := [-71.0/57600, 0.0, 71.0/16695, -71.0/1920, 17253.0/339200, -22.0/525, 1.0/40]
# Shampine's quartic continuous extension, coefficient of u²(1-u)².
const D := [-12715105075.0/11282082432, 0.0, 87487479700.0/32700410799, -10690763975.0/1880347072,
	701980252875.0/199316789632, -1453857185.0/822651844, 69997945.0/29380423]

var first_s: float
var last_s: float
var start: Array
var finish: Array
var residual_m: float
var residual_mps: float
var _h: float
var _k := []
var _change: Array
var _quartic := []


func _sum(weights: Array) -> Array:
	var result := Field.ZERO.duplicate()
	for j in weights.size():
		var w: float = weights[j] * _h
		if w:
			for i in 6:
				result[i] += w * _k[j][i]
	return result


func advance(field: Field, y: Array, first: float, last: float) -> bool:
	first_s = first
	last_s = last
	start = y
	_h = last - first
	for i in C.size():
		var t: float = last if C[i] == 1.0 else first + C[i] * _h
		_change = _sum(A[i])
		finish = y.duplicate()
		for j in 6:
			finish[j] += _change[j]
		var derivative := field.derivative(t, finish)
		if not derivative:
			return false
		_k.append(derivative)
	var residual := _sum(E)
	residual_m = F.norm(residual)
	residual_mps = F.norm(residual.slice(3))
	if not is_finite(residual_m + residual_mps):
		field.stop("precision", "The integration residual exceeds numerical range.")
		return false
	return true


func at(t: float) -> Array:
	if t == first_s:
		return start
	if t == last_s:
		return finish
	if not _quartic:
		_quartic = _sum(D)
	var u := (t - first_s) / _h
	var v := 1.0 - u
	var y := start.duplicate()
	for i in 6:
		var b: float = _change[i]
		var c: float = _h * _k[0][i] - b
		var d: float = b - _h * _k[6][i] - c
		y[i] += u * (b + v * (c + u * (d + v * _quartic[i])))
	return y

@abstract
extends RefCounted
## Translation-only changes of inertial origin supplied by the flight's
## world. Implementations use body age in seconds plus the launch epoch.
## A rigid vehicle has no knowledge of the system, chart or saved fleet.
var launch_epoch_s: float


## Below this distance the local primary cannot change during a tick.
@abstract func inside_m(environment: Dictionary) -> float


## A coast can cross an entire sphere even when both endpoints are outside.
## Resolve the first transition, advancing the fractional remainder in the
## destination frame. Return an empty dictionary for an uninterrupted arc.
@abstract func coast(origin: Dictionary, environment: Dictionary, hz: int, ticks: int) -> Dictionary


## Translate a state at the end of one physical step. Both branches return
## the destination environment, position and velocity in its local frame,
## age of crossing, and the event for the flight recorder.
@abstract func integrated(position_m: Array, velocity_mps: Array, environment: Dictionary, age_s: float) -> Dictionary


## Resolve changes during a measured translation. Inputs are the start
## state, age in seconds, duration, measured external Δv and centre shift.
## Return the final position, velocity, environment and ordered crossings
## with event labels and absolute flight ages. An empty result preserves
## the single-frame drift. Existing point-sampled fields remain valid.
func swept(_p: Array, _v: Array, _env: Dictionary, _age: float,
		_dt: float, _dv: Array, _shift: Array) -> Dictionary:
	return {}


## Express a physical state in a common plotting frame without changing the
## local orbital measurements or the axes used by a maneuver.
@abstract func in_frame(state: Dictionary, frame_environment: Dictionary) -> Dictionary


## Inertial state in the primary expected at a later full solver tick.
@abstract func after(state: Dictionary, seconds: float) -> Dictionary

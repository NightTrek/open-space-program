# Geographic rollouts and checkpoint identity

**Status** · Proposed for human review. These choices describe the current sandbox implementation. They create no new restrictions on destinations, launch counts or orientations.

## Separate intent from flight history

The workshop selects a body by its catalog, edition and body identifier. It edits an optional landing strip or launch pad on that surface. The command carries both the current body key and the proposed placement. A stale editor on the wrong body cannot modify the next launch. The bench stays editable.

The editor and the range each work on a copy. Pressing **Apply** sets up the next rollout. It leaves the range clock, mass, controls and saved vehicle design alone. Selecting a different body starts at its reference point. Reselecting the same body preserves the pad. Retaining a separate list of named sites per world would be a different feature.

A rollout copies both the key and the point, captures the shared clock, resolves the surface frame and installs the physical hardware. Changing the workshop later cannot move a pad supporting an existing rocket or the runway to which an aircraft is returning. Later maneuvers and staging preserve the origin, even after a change of primary. The launch-site preset applies on its own body. A flight over another body never inherits that launch strip. The controller's explicitly selected destination takes precedence.

## Units and conventions

| Field | Meaning |
| --- | --- |
| `lat_rad` | Geographic latitude in radians, positive north. A pole is a valid location. |
| `lon_rad` | East longitude on the body in radians. A stored longitude is in [−π, π). The poles use the prime meridian as the reference tangent. |
| `azimuth_rad` | True bearing in radians clockwise from local north. A full turn wraps to zero. A rocket uses this for its initial roll and proposed flight plane. A plane uses it for the centre line of the strip. |

The default is the equator, longitude zero, bearing east. The editor accepts degrees and displays a preview. The [physical frame](pad-kinematics.md) converts the fixed directions using the launch epoch. A delayed launch sees the surface after the time interval has elapsed. A pilot reads the solved world time, which may lag a partially integrated frame. The camera may interpolate that same frame at the display time.

The point specifies direction and orientation. It supplies no elevation, atmospheric parameters, surface material or weather. The present sandbox uses the current reference sphere. A later terrain catalog can provide a datum, local surface normal and height at the point, with explicit versioning. The Worlds lead owns that interface. A displayed pad is not evidence that the underlying terrain is safe for landing.

## Disk format and historical saves

A session that has never used a nondefault location keeps its existing checkpoint version. When the first nondefault location is accepted, the session uses `vela-workshop/7` with `flightline/7`. The latter stores the future `site` and `pad`. Every flight has its own `origin` and `pad`, including a flight at the original reference point. Moving the editor back to the default does not remove this history. A practice spacecraft inserted directly in orbit has no real launch location and retains the reference value. Its first event distinguishes it from a vehicle launched on the surface.

The decoder reconstructs a detached session before switching the active range. It rejects mixed versions, incomplete placements, unrecognized editions and malformed or noncanonical angles. A canonical saved point only records the historical facility. It cannot prove a particular trajectory without replay. The live pose comes from each saved body. No flight is snapped back to its launch point on load.

## Evidence

Run `python3 tools/check.py --suite launch_pads` for normalization, separate flights on different bodies, an advance after a partial tick and rejection without mutation. Use `python3 tools/check.py --rendered --suite pad_day --phase-timeout 0` for the real workshop, a circuit across the date line, a mid-turn restart, and a later rocket launch. The [editor](pad-editor.md) and [aircraft controller](runway-bearing.md) describe their own controls and reference cases. The coordinates and timings are reproducible test inputs.

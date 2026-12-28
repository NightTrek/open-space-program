# Planning from a pinned map time

**M50-81 · Human review pending.** [Issue #233](https://github.com/NightTrek/open-space-program/issues/233) connects the standalone flight map to the existing [draft action](../../client/sandbox/orbit_plan/action.gd). This is a presentation change. It adds no simulation limit, save field, command or trial budget.

## What the pilot chooses

The map can show a point on a possible coast while the real vehicle is still firing. The flight clock and current altitude remain live above the plot. The inspector below it labels the forecast separately. A pinned marker opens a draft only through **Plan burn**. Clicking the label or ruler alone never writes a maneuver.

The host inherits the current planner checks. It offers planning for a fresh future pin on a paused, manually controlled primary vehicle. A running clock, a pending advance, an active command or an unrelated edit can make the action unavailable. The existing planner explains why. The inspector shows that explanation on focus and keeps it available through the tooltip. A new proposal must preserve these checks or make the change explicit for review.

The draft uses the coast’s solved epoch plus the selected delay. A rounded caption never feeds the planner. When the flight moves, the same delay can point to a different time. The pilot can pause and make a fresh selection. A small positive delay displays as **<0.1 s** so that it remains distinct from the present.

## Alternatives and reversal

The pilot can always open **Burns** with **N** and enter the desired epoch directly. Keeping that route alone requires transcribing a value from the forecast. Automatically pausing upon selection would interrupt a running flight. Automatically replacing an edit could discard unapplied work. The proposed interface leaves both actions with the pilot.

To return to the earlier inspector, restore the original orbital view preload and remove the assignment of the pilot clock in [the flight host](../../client/sandbox/flight_view/view.gd). The standalone event layer retains its original caption defaults. No workshop migration is needed. The [playtest](../playtests/orbit-overview/flight.md) covers both views and the route back to flight.

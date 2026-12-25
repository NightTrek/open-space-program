# Maneuvers on the shared engineering range

**Pending human review.** This connects the [range](flightline.md) with the [maneuver planner](maneuvers.md). The launch, vehicle, trajectory and propellant all come from physical simulation. No extra campaign costs, docking privileges or mission success gates are proposed here.

## One pilot per primary

Each launch owns a frozen blueprint, a stable launch number, its primary craft, separated hardware, activation history and an independent maneuver draft. Reusing the same blueprint starts another flight with a new number and an empty draft. Retiring a launch leaves surviving launch numbers and clocks unchanged.

| Action | Effect |
| --- | --- |
| Plan, edit, undo | A draft can coexist with launch guidance. Revising an armed plan before ignition returns control to the pilot. |
| Arm a valid plan | Take over from launch guidance, neutralize its actuators and save the exact current control state. |
| Engage launch guidance | Validate the replacement before interrupting an active maneuver. |
| Steer, throttle, stage or request manual control | Check the input, stop active guidance and apply the accepted command. A stage separation records the maneuver against the mass before separation. |
| Cancel during firing | Record the delivered impulse, elapsed time and fuel already consumed. The remaining draft can be edited. |
| Inspect a booster or thermal readings | The primary continues following its own program. An independent booster can receive manual controls. |

Use `Runway.burn(action, args)` for commands and `Runway.burns()` for the focused primary's planner. `Runway.companions()` lists the primary bodies in launch order, including the current one. Treat these as live read-only references for the display. Clone snapshots for any worker or rehearsal. A flight's `reason` reports a refused action. The program's `status` and flight events report physical outcomes such as unavailable thrust. An unfired maneuver stays available after an unsuccessful attempt.

## Epochs and physics

The range clock measures seconds from the start of the independent workshop session. The launch epoch plus vehicle age gives the same range instant for every flight. Burn epochs, controller history and vehicle events use seconds since that launch. Selection changes no clocks.

Use `advance(seconds)` for relative intervals and `advance_to(epoch_s)` for a named range instant. For a long jump the display can choose arbitrary intermediate instants and always supply the original final epoch. Every body advances through its own remaining whole ticks, including hardware released inside that interval. Active guidance owns the physical advance of the primary. The flight never advances that body a second time.

At an absolute endpoint the solver checks the requested tick against the actual integrated tick before reconciling its fractional time accumulator. The existing near-boundary convention accepts a shortfall of up to 1e-10 tick. No movement, rotation or fuel change takes place in reconciliation. If floating-point roundoff leaves a whole tick outstanding, the controller advances that remainder through the physical solver. The maneuver stamp then includes the reconciled phase. Invalid epochs, unrepresentable signed 64-bit counters, incompatible clocks or conflicting controllers are errors.

## Compatibility and evidence

`vela-workshop/2` embeds `flightline/2`. Version 1 upgrades in launch order with fresh empty programs and the existing pilot state where available. Version 2 preserves the last issued launch number across retirement. Loading constructs candidates, checks blueprints and clock alignment, validates the program against the primary, reconciles the recorded ignition and outcome times, and swaps the workshop only after all checks pass. Historical manual inputs remain an observation log. A saved state cannot prove the full causal history of every action.

Run `python3 tools/check.py --suite guided_burns`. The scenario launches Spire into a 150 km orbit and arms a 30 m/s forward burn at age 455 s. At 455.515625 s a second launch begins and the workshop is saved to disk. A restored run uses uneven clock batches and compares the entire result with an uninterrupted advance, including stage positions, active guidance, fuel, events and fractional time. Other cases cover two firing vehicles, direct intervention, failed ignition, malformed records, version migration and relaunch.

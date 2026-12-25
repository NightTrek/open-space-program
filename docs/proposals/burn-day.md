# From the assembly bay to an orbital maneuver

**Pending human review.** This is a proposed player workflow for the engineering range. The page adds no new simulation limits, cost, docking permission or campaign requirements. The examples below are reproducible inputs for the stock Spire.

## Flying the example

1. Open **Vertical bay** and roll out Spire. Choose **Guide to orbit**, pause and advance to about T+371 s. Watch the ascent in smaller steps if desired. Check that the insertion is complete, the upper engine is active and the vehicle is above the atmosphere.
2. Select **Burns** or press **N**. Opening the desk pauses the range. On the deck, the chart can show the planet and a draft before a free trajectory exists. During a launch, the existing ascent computer continues until a successful transfer of control.
3. Enter epoch **455** and tangential speed change **30**, leaving both other components at zero. Press Enter in a burn field or choose **Add burn**. Times are seconds on this vessel’s launch clock. The [burn planner](burn-desk.md) explains the vector handles, path picking and target solver.
4. Set forecast duration to **100** seconds and choose **Rehearse**. This assumes the example starts at T+371.25 s. A different starting instant may require a longer forecast. Inspect fuel consumption and the projected high point, then **Arm schedule**. Use **Save** in the top navigation bar.
5. After restarting, select **Restore**. The range reopens paused. Select **Burns**, **To next burn**, then advance by **0.5** seconds. Check **Results** for the measured impulse. Save again while firing.
6. Restore, select **Flights** and follow the separated stage. Advance by **16** seconds, return to **Primary** and inspect the recorded result. The launch computer and burn queue belong to the primary vehicle. The stage still accepts its own manual controls. Changing the view leaves the primary’s guidance intact.
7. Roll out another design. The Target selector lists other primaries by persistent launch number, including vehicles with duplicate names. A suitable trajectory, time and propulsion budget are needed to obtain a transfer. The companion forecast follows the chosen vehicle’s immediate physical state. A later manual command or automation on that vehicle can change the encounter.

## Input and ownership

**Flight**, **N** or Escape returns to the previous flight camera or map and pauses the clock. Escape first releases a focused numeric field. Space toggles normal speed outside text fields. Flight steering, staging and throttle shortcuts stay with the ordinary cockpit. Choose **Take manual control** there to stop active guidance. The underlying range keeps the schedule and live progress. Draft fields that have not been added or updated remain local to the editor.

The planner uses the Workshop checkpoint and the existing shared range clock. Each vehicle has a separate launch epoch. A burn’s scheduled time is its vessel’s age, while reports can also show the range clock. A step advances all range vehicles, including separated hardware. The desk submits commands to the flight aggregate and receives readiness, failure, progress and receipt data from it. It never advances an individual body directly.

## Long advances

The requested endpoint is the starting range clock plus the exact interval entered. The host gives the solver absolute intermediate epochs and always ends at that original endpoint. Each vehicle derives its own whole and fractional ticks from its rollout time. Adaptive batches target about half a display tick of CPU work so input remains available. The batch size changes with computer load. It never changes solver frequency or rounds a typed interval to a display step.

While a jump is pending, the gauges refresh once per displayed frame. A costly exterior frame leaves the same amount of time for simulation and input before another exterior update. The controls and final image refresh immediately after a command or on reaching the endpoint. This is a proposed rendering policy for slow software drivers. Normal play retains the regular camera update path.

## Reproduction

Run `python3 tools/check.py --suite burn_day` and add `--rendered` for screenshots. The journey uses seven fresh processes sharing a disposable profile. It starts in the vertical bay, uses the real bay, guidance and clock controls, then checks the scheduled, firing and completed checkpoint states, the second launch, transfer target identity and a manual takeover. The separate `maneuver_ui` suite covers two moving orbital vehicles and a finite intercept proposal. Existing `flyline_ui` and `hangar_day` journeys exercise the original flight paths.

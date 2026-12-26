# Docking in the sandbox

**Pending human review.** This connects the [range operation](coupled-range.md) and [3D flight controls](berthing-ui.md). The defaults below are examples for practice. They establish no unlock, required mission, mandatory tutorial or distance cutoff.

## Try the sample kit

1. Roll out the current design in the assembly bay. Open **Flights** on the flight range, then **Practice docking**.
2. The preview shows Plover opposite Beacon House. Use the arrows or menus to inspect a different design. The choices include the active bench, saved designs and copies of earlier launch plans. The preview labels the exposed connectors, their size and axial load, the chaser's attitude jets and the monopropellant loaded.
3. Keep the 200 km altitude and 40 m gap for a first approach, or edit the altitude, gap, lateral offsets and closing speed. Drag around the preview to see both craft. **Range** or **Esc** returns without creating flights. **Create two flights** commits the two chosen plans as new vehicles. Both start paused.
4. Choose **Guide in** or press **G**, enter 5 seconds and choose **Advance**. Check the decreasing gap, closing speed and remaining propellant. Choose **Save**. Use **Restore**, then **Flights → Open docking** to resume from either vehicle.
5. Advance another 13 seconds with the default kit. A lock records the measured compression, impulse, energy and time of contact. Use **Release**, then advance 8 seconds to see the craft drift apart. Return to the range and choose **Flights → End approach** for independent flight.

## Approach existing spacecraft

Choose **Flights → Pair flights**. Both lists use stable launch IDs. Inspect the actual separation and relative motion. Selecting another collar changes the preview. Neither participant is reconfigured or moved. Use the maneuver planner before final approach when a substantial transfer is still needed.

**Take control of both** hands off the two primary flight controllers and cuts controllable thrust. The receiver follows its own trajectory. Select **Activate jets** for a chaser with installed monopropellant nozzles, or leave them as fitted. The operation can be reopened later through **Flights** on either primary. A separate **Activate jets** action appears there when the chaser has no lit jets.

Returning from the docking display pauses the shared clock. It keeps the approach or locked joint in place. The ordinary range controls can take over from an unlatched approach. Flight logs show both stable launch IDs and local event times. An attached pair needs release before either launch can retire. A restored workshop is paused at the last completed instant. Pending display work, camera changes and unconfirmed setup edits remain local to the display.

If the chaser exhausts its usable monopropellant, check its flight history for the depletion time. To attempt a rescue, choose **Flights → End approach** and then **Pair flights**. Choose the ship with fuel and translation jets as the new chaser. Select the stranded ship as the target and activate the chaser's jets if needed. The two ships retain their positions, velocities, attitudes and tank contents.

## Evidence

Run `python3 tools/check.py --suite docking_day --phase-timeout 0`. Add `--rendered` with a graphical display for visual evidence. Each phase starts the shipped sandbox in a separate process. The test drives actual controls through inspection, practice, restart during a physical approach, receiver-side capture, another restart, retirement of an unrelated launch, separation, a live rematch on the same spacecraft, a metered manual pulse and returning to the assembly bay. The independent [solver checks](berthing.md) exercise impact response and controller accuracy.

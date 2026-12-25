# 14 · Plan a burn, rehearse it and check the result

Run the sandbox and roll out **Spire** from the vertical bay. Keep the 150 km target, select **Guide to orbit**, then **Pause**. Use **Advance** to reach about T+371 seconds. The computer should report **Orbit established** with the upper engine still available. If you flew another design, check the installed engine, stage, remaining propellant and steering before planning.

## Lift the opposite end of the orbit

1. Open **Burns** or press **N**. Point at the current path to read a predicted altitude and time. Click the path or the timeline to place a draft. The desk pauses the shared clock, including any other flights.
2. Enter **455** under Epoch and **30** under Tangential. Leave Outward and Normal at zero. Choose **Add burn**. An epoch is the number of seconds since this particular flight launched. A step is the number of seconds you want to pass. If your ship has already passed T+455, pick a later epoch to leave time for the turn.
3. Compare the pale dashed coast with the mint forecast. A forward burn around a circular orbit lifts the far end. Spire's initial low point is about 150 km and the forecast high point is about 208 km.
4. Starting near T+371, set the forecast duration to **100** seconds and choose **Rehearse**. Choose a longer duration if the burn would fall outside this interval. The engine now fires in a separate simulation. The live ship keeps its attitude and fuel. Look for ignition, cutoff and the fuel estimate.
5. Choose **Arm schedule** when ready. **To next burn** takes you to ignition. Advance **0.5** seconds, then inspect **Results**. The requested velocity change, measured velocity change and remaining error should all be visible. Use **Save** here to try restarting during a burn.
6. Advance another **16** seconds. In the example, Spire delivers 30 m/s and spends about 38.15 kg of propellant. Compare the high point and fuel with your rehearsal. The recorded engine expenditure can exceed the requested change when steering costs thrust.

## Edit in three dimensions

The following screenshots use two test ships, Aurora and Quay. In a new game, fly a second vehicle from either bay to populate the Target list.

![Three colored handles on a draft maneuver, next to the numerical inputs](assets/maneuver_axes.png)

| Handle | Motion for a positive value |
| --- | --- |
| **P** · Tangential | Along the forward local horizontal. Velocity can also have a radial component. |
| **R** · Outward | Away from the centre of the current body. |
| **N** · Normal | Perpendicular to the plane, in the direction of position crossed with velocity. |

Drag a handle to experiment. Hold Shift for fine adjustment or Ctrl for a larger change. A handle pointing toward you can be hard to grab. Rotate the view by dragging empty space or type the value. Right-drag pans, the wheel zooms and **Fit** recentres. A timeline tick can be dragged to change a burn's epoch. Use **Update burn** to keep an edit or **Undo** to recover an earlier schedule.

![Finite simulation with the ignition and cutoff marked along the arc](assets/maneuver_simulation.png)

The quick plot applies the whole change at one instant. The rehearsal steers, spools the engine, draws real propellant from a copy of the active stage and measures the resulting path. A long burn can miss the quick plot. A missing feed, an inactive engine or insufficient control authority can prevent execution. Rehearse after changing the hardware. Completed burns and fuel consumption remain part of the flight history.

## Meet a second vehicle

![A transfer proposal for Aurora and Quay with departure and matching burns](assets/maneuver_transfer.png)

Open **Target**, choose a second launch by its number, and supply a departure epoch and a flight duration. **Plot transfer** computes a candidate departure and a velocity match, then evaluates the intercept on copies of the vehicles. Inspect the miss distance, relative speed and propellant. Try another departure or duration if the solution is poor. The companion may follow a different path after further commands.

**Use both burns** replaces the pending schedule. Review or undo the change before arming. A close approach alone does not attach two vehicles. To interrupt guidance, disarm the schedule or return to flight and select **Take manual control**. A burn interrupted during firing leaves a record of what the engine already delivered.

## Verify the journey

Run the following from the project directory. Add `--rendered` to each check on a machine with a display. The first test starts in the production scene and follows Spire through seven independent processes, including two restarts across the scheduled burn. Companion tests compare the orbital solution with the real solver and exercise cancellation and invalid saves.

```sh
python3 tools/check.py --suite burn_day
python3 tools/check.py --suite maneuver_ui
python3 tools/check.py --suite guided_burns
python3 tools/check.py --suite maneuvers
```

See the [controller and solver](proposals/maneuvers.md), [range clock and checkpoints](proposals/guided-burns.md), [camera and controls](proposals/burn-desk.md) and [CPU measurements](proposals/solver-performance.md) for proposed implementation details and remaining approximations.

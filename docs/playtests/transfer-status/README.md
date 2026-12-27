# Check a new transfer after stopping a rehearsal

A cancelled rehearsal leaves the current plan intact. A new departure
and capture arrive together for review. They replace the plan only when
you choose **Use both burns**.

## Try it in flight

1. Roll out **Spire**. Choose **Guide to orbit** with the 150 km target.
   Pause in orbit at about T+420 s.
2. Open **Burns** and add a burn at T+500 s with 30 m/s tangential.
   Keep the schedule unarmed.
3. Choose **Rehearse** and then **Stop forecast** while it runs.
   Check for “Forecast cancelled.” under the time ruler.
4. Return to **Flight**. Open **Map → Open atlas → Transfer**.
   Keep **Skein** selected. Choose **Find transfer window**, then
   **Review burns**.
5. The planner should open on **Target**. Check for “Review the 2 burns”
   under the ruler and the original scheduled burn count. The flight
   clock should still be paused. If the solver reports a new problem,
   read that message before continuing.
6. Choose **Use both burns**. Check that two burns are scheduled and the
   schedule is still unarmed. Choose **Undo** to recover the T+500 s burn.

## Repeat with the test flight

Run `python3 tools/check.py --suite transfer_status` in the project root.
Add `--rendered` to capture the planner. The test uses the short Aurora
and Quay flight for a reproducible departure at T+60 s and capture at
T+670 s. The picture shows the planner area during review. The original
burn at T+120 s still occupies the schedule.

![Transfer review with two proposed burns, a single scheduled burn and a prompt to review before replacing the plan.](maneuver_transfer_status.png)

The test also sends an incomplete offer and simulates a rejected
projection. Each warning must survive a refresh. A complete, successful
review should clear it. The queue, flight state and original offer stay
unchanged until the pilot accepts the replacement.

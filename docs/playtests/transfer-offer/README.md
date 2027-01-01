# Change a transfer time before accepting both burns

[M50-154 · #436](https://github.com/NightTrek/open-space-program/issues/436) · Godot 4.7.2 · 1280 × 800

## Try it paused

1. Roll out **Spire** in a fresh sandbox. Press **F3**. Choose **Flights →
   Practice docking → Create two flights** with the default Plover and
   Beacon House. Choose **‹ Range → Flights → End approach**.
2. With Plover active, press **N**. Set **Step** to `12.03125` and click
   **Advance** once. Stay paused at **T+12.03 s**. Leave the schedule unarmed.
3. Open **Target** and select **Beacon House** by name. Set **Forecast
   duration** to `2`, **Departure** to `75.5` and **Flight time** to `120`.
   Click **Plot transfer**. Wait for **Depart T+75.50 s** and **Match
   T+195.50 s** with **0 scheduled / 0 flown**.
4. Click **Flight time**. Press **End**, then **Shift+Left** to
   [select the last zero](selection.png). Park the pointer over **Use
   both burns**. Press **Delete** and immediately click without moving it.

   [The original planner](before.png) opened **Burn** with the old pair
   scheduled. [The fix](after.png) keeps **Target** open with `12` visible,
   **Use both burns** disabled and zero burns scheduled.
5. On the fixed build, click **Plot transfer** again. Check **Match T+87.50 s**
   and click **Use both burns**. Click the second burn marker on the ruler to
   [check Burn 02 at T+87.50 s](fresh.png). **Undo** should restore the empty schedule.

## Reproduce the timing

The screenshots use the practice pair alone. The manual route also keeps
Spire on the pad. The replay sent Delete, mouse down and mouse up in one
frame. If the button disables before you click, you exercised the slower path.

```sh
python3 -B tools/check.py --suite transfer_offer --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite transfer_offer --rendered --jobs 1 --phase-timeout 0
```

The suite also checks **Departure**, pending calculations, **Rehearse**,
Atlas review and Undo. Changing `120.00` to `120.0` keeps the proposal.
Incomplete exponents such as `120e-` remain a separate parsing issue (#437).

On `6ffbb5db`, 18 of 193 checks failed in each mode. The first was
`BURN_DAY.duration.offer.flight.dispatch`. The fix passed all 193
headless. The first rendered run reported 183 checks. It passed 182
and failed `BURN_DAY.duration.offer.depart.fitted` before Delete. Ten
dependent checks never ran. An unchanged rendered retry passed all 193.
The cause of the first failure remains unresolved. The worker check
still has its original 30-second deadline.

AI-assisted implementation, tests and playtest by OpenAI Codex.

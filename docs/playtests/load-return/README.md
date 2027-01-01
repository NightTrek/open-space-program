# Return to flight from Load paths

[M50-167 · #476](https://github.com/NightTrek/open-space-program/issues/476) · Godot 4.7.2 · 1280 × 800

With **Load paths** open and nothing focused, press **B** to return to flight.
To see where you will go first, press any direction on the D-pad. The amber
outline marks **‹ Flight**. Press **A** once to go back.

## Try it at the pad

1. Fly a fresh Spire, keep it paused and press **F3**. Click **Sensors**,
   press Tab twice, then Enter. Check that **#1 Wayfinder** is selected.
2. With the pointer away from the buttons, press and release D-pad Down.
   Compare [the original view](before.png) with [the focused button](after.png).
   Only the outline around **‹ Flight** changes.
3. Press and release **B**. Check the [return to flight](flight.png).
   The same ship is at T+0, stage 0 and zero throttle. The clock is paused.
4. Reopen the page. Try **A** on **‹ Flight** with and without an accept
   binding. Each new press should return once. Holding A as focus moves
   onto the button must not trigger a return.
5. Edit **Step**. The first **B** ends the edit without advancing time.
   With the part list open, **B** closes the list first. Neither action
   should take you back to flight.

6. With **Stage** focused, hold Enter. Press and release controller **B**
   before releasing Enter. Repeat with controller **A** mapped to Accept
   in place of Enter. In both cases, Flight should open once. The ship
   must stay on stage 0.

## Keep the clock paused on return

1. With a fresh Spire, open Load paths as above. Use a controller whose
   A button has no `ui_accept` binding. Press D-pad Right to focus **‹ Flight**.
2. Press **A** and keep it down. Flight opens. Press D-pad Right twice
   to move focus to **1×**. The green button should still be **Pause**.
3. Deliver another A-down from the same controller before A-up. A physical
   pad may only send one press. The test below sends the duplicate through
   Godot's input parser. Check both the green selection and the elapsed ticks.
4. Release **A**. A new tap should start the clock once. A second controller
   can still make its own selection without waiting for the first one.

| Duplicate A-down on the review build | Same input with the fix |
| --- | --- |
| ![1× turned green before the first release](held-before.png) | ![Pause stays green with the outline on 1×](held-after.png) |

The earlier version advanced 32 ticks during this capture. With the fix,
the frame after the duplicate matched the frame before it byte for byte.
The fresh tap then produced the image on the left. The separate X11 replay
went from 39/41 to 41/41. It also exercised controller reconnection.

For the mapped case, start a normal A press on **‹ Flight** or **Play**.
Leave with B or Escape while still holding A. Right twice and a repeated
A-down should leave the clock paused through release. The suite checks
both ways out for each button.

## Repeat the checks

```sh
python3 -B tools/check.py --suite load_return --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite load_return --rendered --jobs 1 --phase-timeout 0
```

Both runs now cover 159 checks. To reproduce the 11 failures before the
fix, start from [8282714b](https://github.com/NightTrek/open-space-program/commit/8282714b3787e7968c1a901b7d51edd3b5c000d8), bring in main at `6f03ea02` and apply only the
updated `load_return.gd` and `load_return.json`. The first failure in
both runs is `PROGRAM.load_return.speed.down`. The two production files
resolve the failures without changing flight timekeeping.

The [earlier suite](https://github.com/NightTrek/open-space-program/tree/8282714b3787e7968c1a901b7d51edd3b5c000d8/tests/flightline) had 105 checks in each mode. All passed on that
revision. With the original page at `88a1584a`, 18 failed, starting at
`PROGRAM.load_return.fresh_b.return`.

For the held Stage comparison, put that 105-check suite on the
first [review build](https://github.com/NightTrek/open-space-program/commit/bbb2284aed8fb31c9df6b08e638ed1a67a52b3b4)
and repeat both commands. That version briefly disabled Stage during
return. All 105 observations matched the version without that toggle.
At B-down the button had emitted one down, one up and no activation.
B-up and the original release left the session unchanged.

The first three X11 captures come from a separate replay with
`Input.parse_input_event` on logical controller 0. All three matched
the first review build byte for byte. The tests simulate a controller
disconnect. No physical pad was used. The code, checks and replay
were prepared with AI assistance.

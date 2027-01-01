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

## Repeat the checks

```sh
python3 -B tools/check.py --suite load_return --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite load_return --rendered --jobs 1 --phase-timeout 0
```

Both modes passed 105 checks. With the same tests and the original page
at `88a1584a`, 18 failed in each run, starting at
`PROGRAM.load_return.fresh_b.return`.

For the held Stage comparison, put the revised test and manifest on the
first [review build](https://github.com/NightTrek/open-space-program/commit/bbb2284aed8fb31c9df6b08e638ed1a67a52b3b4)
and repeat both commands. That version briefly disabled Stage during
return. All 105 observations matched the version without that toggle.
At B-down the button had emitted one down, one up and no activation.
B-up and the original release left the session unchanged.

The three X11 captures come from a separate replay with
`Input.parse_input_event` on logical controller 0. All three matched
the first review build byte for byte. The tests simulate a controller
disconnect. No physical pad was used. The code, checks and replay
were prepared with AI assistance.

# Move between Launch and Back in Flight centre

[M50-171 · #484](https://github.com/NightTrek/open-space-program/issues/484) · Godot 4.7.2 · Linux X11 · 1280 × 800

The gold outline shows where Enter will act. The green **At bench**
label marks the active design.

1. Start with Spire and zero flights. Press F1. Vertical bay has focus.
   Open bearing and Resume flight are unavailable.
2. Press Shift+Tab once to [focus Launch from Vela…](start.png).
   Press Right once and compare the two frames below. Press Left to
   return to Launch. Repeat with the D-pad.
3. The chooser should stay closed until you press Enter on Launch.
   Then Shift+Tab to Roll out and press Space. One flight should open
   on the paused range.
4. Press F1. Resume flight has focus. Tab twice to reach Back.
   Left should reach Launch and Right should return to Back.
   The flight should stay paused.

| Right from Launch on the original build | Right with the focus links |
| --- | --- |
| [Vertical bay gets focus](before.png) | [Back gets focus](after.png) |

Keyboard Right and simulated D-pad Right gave identical frames in
each build. The captures show the empty fleet. The test also checks
Left independently, Tab and Shift+Tab order, vertical navigation,
the bay pair, the flight actions and the workshop snapshot.

## Run the regression

```sh
python3 -B tools/check.py --suite header_arrows --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite header_arrows --rendered --jobs 1 --phase-timeout 0
```

The first failure on `6ffbb5db` was
`PROGRAM.centre_input.header.empty.key.right`. Eight of 38 checks
failed on the original code in each mode. All 38 pass with the two
focus links.

AI-assisted implementation, review and testing.

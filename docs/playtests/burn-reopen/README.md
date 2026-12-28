# Reopen a draft without scheduling it

[Issue #340](https://github.com/NightTrek/open-space-program/issues/340) · [Original build 26de50e3](https://github.com/NightTrek/open-space-program/commit/26de50e37216ef684f35c514c321bdab6b1abb77) · Godot 4.7.2 stable · Linux X11 · 1280 × 800

Escape keeps the work in progress. When N brings it back, a fresh mouse press can reach **Add burn** before the button is drawn. Even a burn with zero Δv uses a node ID and adds an Undo entry. The trajectory alone can hide the error.

| After the same early press | What the pilot sees |
| --- | --- |
| [Before](before.png) | Burn 01, **Update burn**, one scheduled and Arm schedule available |
| [After](after.png) | New burn / draft, **Add burn**, zero scheduled, Discard available and Arm schedule disabled |

The two images show the settled result. The test also records button signals, draw count, requests and workshop state to establish when the press began. The control images taken after a deliberate click are byte-identical to each other and to the original early-click image.

## Repeat the input

1. Roll out Spire. Activate Guide and pause in the same input batch at tick zero. Advance 366 s. Check manual control, a paused clock and tick 43,920.
2. Open Burns with N, press Escape, then M. Pin AP. Pan from (590, 260) to (520, 370).
3. Click **Plan burn** at (902, 435) and release. Let the T+865.908763 draft draw. Press Escape to return to the pin. Check the schedule is empty.
4. Press and release N. In that same frame move two pixels left to (900, 435) and click. Try again holding the press through the first draw. Neither gesture should add a burn.
5. Repeat with the button already drawn before pressing. Look for exactly one Add at the original epoch. Undo should remove that row, keeping the used ID consumed.

The regression sends the events to the running game viewport. It waits for an initial Plan visit to settle and checks each reopening separately. These are input ordering checks. They do not measure monitor latency or how often a person hits this sequence.

| Press on this N visit | Original Add requests | Updated Add requests |
| --- | ---: | ---: |
| Down and up before the first draw | 1 | 0 |
| Down before draw, up after | 1 | 0 |
| Pointer stays at (902, 435) | 0 | 0 |
| Press just outside at (889, 435) | 0 | 0 |
| Down and up after draw | 1 | 1 |

## Run the regression

Use a display for the rendered commands. To reproduce the original failures, run the new test files and suite manifests against the linked original build.

```sh
python3 -B tools/check.py --suite burn_reopen --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite burn_reopen --rendered --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite map_burn --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite map_burn --rendered --phase-timeout 0 --jobs 1
```

The original build failed nine checks in each mode. Check 12, `PROGRAM.burn_reopen.early.capture`, observed a pressed button and a down signal. On release a single Add reached the schedule. The update passed 65/65 headless and 69/69 rendered. Both modes also check the retained edit, hover, clock, manual owner, flight events and Undo history. The new guard lasts until the shared Add or Update button draws on this visit or the planner closes. It uses no timer.

## A typed draft

The existing `map_burn` check had a second way to reproduce this. It entered 13.75 m/s, left the planner, returned with N and pressed Add before the first draw. With the input fix alone, `PROGRAM.map_burn.apply` failed because that press had left the schedule empty. The rest of the test expected a scheduled burn. Seven checks failed in each mode, and reading the absent row interrupted five more checks.

The updated test keeps that first tap. It checks that the draft, schedule, focus and clock survive, observes the button draw, then repeats the tap at the same point. The original build fails just the three new checks. The fix passes 334/334 headless and 336/336 rendered. All 331 and 333 original checks retain their order, expectations and observed values from the clean build.

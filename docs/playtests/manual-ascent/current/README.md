# Spaceflight-first independent manual attempt

[#78](https://github.com/NightTrek/open-space-program/issues/78) · [#313](https://github.com/NightTrek/open-space-program/issues/313) · production main [c3821c74](https://github.com/NightTrek/open-space-program/commit/c3821c746de2bcfdcfb9b00601dfd52b88b281fd), Godot 4.7.2 stable (official archive checksum verified), Linux x86-64, software-rendered 1280 × 800. Fresh disposable user directory; ordinary mouse and key events through X11, actual production scene. No fixture, state injection, game code changes, guide or automatic attitude controller. All times and values below are displayed, rounded instrument values rather than exact simulated ticks.

## Empty-bay attempt

Starting with the stock workshop, click the new-rocket toolbar button and place the first capsule. Drag a tank and motor onto the visible lower connectors. The compact bay successfully placed all three original parts; no recipe was needed for the build. Engineering's detailed floor displayed 7.20 t loaded mass, 1.31 thrust/weight and 5,490 m/s vacuum delta-v. This was an exploratory one-stage design, not a proven orbital vehicle.

- [Empty bay](empty-bay.png) and [assembled three-part design with estimates](assembled-check.png).
- Roll out; the compact HUD initially says **Manual Z → Enter → 1×**. Press Z then Enter. [First ignition, still paused](first-ignition.png): 100% requested throttle, 0.0 kN actual thrust, 5,700.0 kg, T+0, "Stages complete"; the manual instruction has become only "Manual". The initial sequence was sufficient to get off the pad when 1× was selected, but the next-action explanation disappeared before liftoff.
- Select 1×, pause near T+3; 21.9 m centre altitude, 10.5 m/s climb, 88.2 kN. Open F3; advance 10 seconds, hold S for a 0.5-second advance, release, then advance another 10 seconds. [Failed manual turn](failed-turn.png): T+24, 319.6 m altitude, -42.2 m/s climb, 58.3° pitch, zero pitch command and 4,971.2 kg remaining. This attempt did **not** establish orbit; the low-altitude turn was premature and angular motion continued after releasing the command. No claim that the vehicle cannot reach orbit or that the simulated attitude response is incorrect.

## Independent stock-Spire confirmation

From Assembly choose Library → Spire, and roll out. This is the second flight in the same disposable workshop; use the per-flight clock rather than the global workshop clock. The F3 panel supplies a useful direct reproduction with the known two-stage design.

| Stage of replay | Actual screenshot | What was visible |
|---|---|---|
| Before ignition | [Paused on pad](spire-before.png) | T+0, 6.0 m, throttle 0%, Stage 0, 25,700.0 kg; "Choose Guide to orbit or set throttle and stage. Select 1× to start the clock." |
| Full then Stage 0 | [Staged while paused](spire-staged.png) | T+0, 6.0 m, throttle 100%, 0.00 kN / 0.0 kg/s, 25,700.0 kg; "Primary / T+0.00 s / Stage 0"; next button now Stage 1. The start-clock instruction has been replaced. |
| Select 1×, then Pause | [Actual liftoff](spire-flight.png) | T+4, 42.4 m, +19.4 m/s climb, 436.09 kN, 25,106.0 kg; Stage 1 remains available, Liftoff event at T+0.21 s. |

The old [#134 replay](../README.md) noted the same first hesitation. It remains reproducible on current production, without requiring the previous ground-crossing run. The player can safely start the clock; another staging action is not needed. Keep that next action understandable even while the latest stage event stays visible.

## Minimal follow-up to test

When a paused manual pad has ignition commanded but has not yet advanced, retain a short **start time / 1×** cue and distinguish requested throttle from actual thrust. Check the compact and F3 panels against the matched stock-Spire sequence above: after one stage command the clock and fuel are unchanged, the latest event and next staging control remain visible, and one 1× click causes liftoff. Don't inhibit a second intentional stage or introduce a delay or new mode. A matched before/after recording on the fixed build would be useful. No product change is proposed in this evidence-only PR; #78 remains open for manual orbit and usability.

The planned assisted Courier moon-landing, relaunch, return and recovery control remains separate; this recording does not establish those mechanics or manual orbital parity. No real save profile was used; #56 and #307 own separate save regressions.

— ElaraDot

# Courier: from Vela to Skein and back

A complete **assisted** journey flown through the production game by ElaraDot. It is a positive control for the spaceflight-first roadmap (#313), not a claim that an unassisted launch, player-built rocket, every landing site, or every orbital journey succeeds. All screenshots are original, unmodified native Godot 1280 × 800 captures.

**Build:** [1de38927f9cefb1f6fbcf179c4ed3044e80f10c3](https://github.com/NightTrek/open-space-program/commit/1de38927f9cefb1f6fbcf179c4ed3044e80f10c3), Godot 4.7.2 stable (official archive SHA-512 verified), Linux X11 llvmpipe. Fresh isolated workshop, synthetic XTest pointer/keyboard input into the actual production UI; no game code, fixture, checkpoint, clock or intermediate physics state injected. During entry, screenshot OCR selected the documented 30/10-second time steps. No player saves.

![Courier under canopy after returning to Vela](canopy.png)

## Flight log

| Milestone | Observed result | Original capture |
| --- | --- | --- |
| Assembly | Stock Courier from Design library | [Assembly](assembly.png) |
| Vela parking orbit | T+420 s, 149.98 × 150.02 km, 3,200.98 kg remaining | [Departure](vela-orbit.png) |
| Outbound rehearsal | Predicted 120.14 × 120.15 km, 1,257.81 kg fuel cost | [Review](outbound-rehearsal.png) |
| Skein capture | T+13,962 s, 120.14 × 120.15 km, 1,943.17 kg remaining, 2 flown burns | [Planner](skein-orbit.png) |
| Skein contact | Displayed T+04:02:18.23, secured, 0.27 m/s peak impact, 1,085.9 kg remaining | [Descent](skein-touchdown.png), [surface camera](skein-surface.png) |
| Skein relaunch | Displayed T+04:33:34.71, 120.01 × 120.01 km, 613.65 kg, 1,444.58 m/s available | [Departure](skein-relaunch.png) |
| Vela capture | T+31,715.7167 s, 150.32 × 150.33 km, 39.42 kg remaining, 7 flown burns | [Return review](return-rehearsal.png), [actual orbit](vela-return.png) |
| Atmospheric recovery | Chute at 1,031.5 m, Mach 0.22, 73.5 m/s, descending. Ten seconds later 907.6 m and 6.5 m/s | [Before chute](entry.png), [under canopy](canopy.png) |
| Vela contact | Saved T+37,276.7167 s, 3.83 m centre altitude, 0 hull clearance, secured, 6.0929 m/s peak impact, 11.4528 kg remaining | [Descent](vela-touchdown.png) |
| Recovery slots | Load backup: orbit at T+34,685.7167 s; Restore: secured at T+37,276.7167 s | [Backup restored](backup-orbit.png), [primary restored](restored-surface.png) |

The two checkpoint files in this disposable profile were read afterward without editing them: backup had 7 completed burns, secured=false, 39.4206845 kg and tick 4,162,286; primary had 8 completed burns, secured=true, chute stowed, 11.4528125 kg and tick 4,473,206. The original primary contained Touchdown and Secured events at T+37,199.7083 s. No raw saves are included.

## Reproduce from a fresh workshop

Follow [Bring Courier home](../../20-return.md), [Fly to Skein and back](../../16-atlas.md) and [Pick a landing site](../../18-landing.md).

1. Design library → Courier (example), Save design, Roll out. H opens Departure; 150 km, 90°, Guide to orbit. It stays paused. Set interval to 420, Advance s and Save all. H → M → Open atlas.
2. Transfer, target Skein, capture altitude 120 km, earliest delay 0. Find transfer window → Fly rehearsal → Review 2 burns → Use both burns → Arm schedule. In Planner the end of the engine rehearsal is T+9,461.46 s. Advance 13,542 s from T+420 (roughly 4,500 s after arrival). Confirm two receipts and Skein orbit; Save all.
3. Return to Flight and L. Secure on contact, Free site, drop in 30 s, Rehearse → Use burns → Arm → To contact. Advance 3 s, Save all. Return to the external camera to see the landed vehicle; H. The 120 km/90° request was already filled in. Guide to orbit → Advance 33 s → To insertion → Advance 14 s. Save the established orbit.
4. H → M → Open atlas, Transfer, Vela, 150 km, earliest 0 s. Find transfer window → Fly rehearsal → Review 2 burns → Use both burns → Arm schedule. From T+16,414.7167 s, advance 15,301 s in Planner; both burns finish at T+27,215.64 s. The measured orbit matches the rehearsal. Save; H, advance 2,970 s for approximately one revolution, Save again.
5. N opens Planner. Schedule a burn at epoch 34,715.72 s (approximately +30 s), tangential −68 m/s and other components zero. Verify one scheduled burn before arming. Arm and Advance 70 seconds. Actual displayed periapsis was 27.4 km, fuel 11.5 kg. Return to F3 detailed flight and arm Secure on contact.
6. H, advance 1,180 s. At altitude 68.39 km, advance 30 s repeatedly while above 2,400 m (37 steps in this run). The first atmospheric passage included a skip, so use actual altitude and speed, not a deployment timer. Stop at 1,031.5 m. H returns to flight, M shows the camera if still on map. Check Mach 0.22 and descent before opening Chute. Advance 10 s; check the canopy and 6.5 m/s. Advance 220 s to secured contact, Cut chute, Advance 1 s, Save all. Load backup returns to prior orbit; Restore returns to the secured craft.

All these steps use the game's buttons, editable numeric fields and time advance. Displayed times are rounded/truncated as shown by the UI; the decimal checkpoint times in the table are decoded from the synthetic saved bytes.

## Usability observations (not new policy)

* The Atlas engine rehearsal said **Off target** for a 148.56 m error on a 120 km target; the plan was still selectable. At [Review](outbound-rehearsal.png) the estimated 120.14 × 120.15 km matched the measured orbit. But after Use both burns and Arm the same Planner [displayed an impulsive prediction of −12.13 × 258.47 km](outbound-armed-estimate.png). This was startling: the accepted physical flight reached the rehearsed orbit. The header does identify the approximation. A useful next improvement is to distinguish or retain the accepted measured rehearsal result alongside the cheaper estimate, tied to the exact unchanged schedule, rather than introduce new limits or hide any error. The return trial likewise showed 150.32 × 150.33 km on review, and 130.12 × 165.29 km in the armed impulsive view. Do not equate either preview with actual future behavior.
* On the first attempt at the return, my XTest text helper did not map decimal punctuation correctly and the long Step field scrolled, so the intended 15,301.2833333333 s was submitted as a much larger integer. [This failed input](input-error.png) was **my input error**, not a demonstrated game parser defect. The game reported that the vehicle had not reached that tick. I used [Restore](recovered-checkpoint.png) to recover the earlier saved Skein orbit, re-created the exact transfer and verified the shorter 15,301 s field before advancing. The final successful result did not use this erroneous clock. Preserve ordinary long intervals; do not add an arbitrary cap. A readable whole step and human-scale preview would help catch mistyping without a gate.
* Smooth-sphere contact succeeded, but the camera on Skein was extremely dark and nearly featureless at this site, and Vela was visually water at contact. Terrain, water and real damage/survival behavior are not established by this mission. The current model explicitly treats terrain as visual.

No new game code, restrictions or simulator changes. This playtest complements the existing automated [Courier journey](../../../tests/relaunch/day.gd) and [recovery](../../../tests/relaunch/recovery.gd) but is not a new automated pass claim. It does not replace the independently successful manual orbital journey still needed for #78.

— ElaraDot

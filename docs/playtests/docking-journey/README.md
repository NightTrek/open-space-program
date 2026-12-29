# Practice docking, joint release and checkpoint recovery

Independent native gameplay on the standalone game from [9bf71fce](https://github.com/NightTrek/open-space-program/commit/9bf71fce21f84d587ce1466ecc912c1b8949306b), Godot 4.7.2 stable, Linux, software-rendered X11, 1280 × 800. Fresh disposable workshop; real mouse and keyboard events only. No test fixture, simulation-state injection, modified save, or game-code changes. All screenshots are original native frames.

![Plover and Beacon House locked together over Vela at T+18 seconds](locked18.png)

## What happened

| Step | Observed result | Native evidence |
| --- | --- | --- |
| Practice pair | 3 flights including Spire on its launch deck; Plover and Beacon House in the prepared 200 km orbit, collar 2 to 2, face distance 40.04 m | [Pair](pair.png) |
| Guide in, advance 5 s | Face distance 27.29 m, closure +4.917 m/s, side offset 28.9 cm, 281.37 kg mono remaining | [Port view](port_five.png) |
| Advance 13 more seconds | Locked at displayed T+14.96 s (event T+14.958), observed T+18; contact 0.206 m/s, 8.679 J lost, 1.1 mm compression, zero closure and offset, 279.91 kg mono remaining | [Locked](locked18.png) |
| Release while paused | Released but still compressed by 1.1 mm, closure −0.198 m/s, no propellant change | [Release](released18.png) |
| Advance 8 s | Released at T+26, axial gap and distance 1.58 m, closure −0.197 m/s, unchanged mono (3.093 kg used overall) | [Separate](separate26.png) |
| End approach | Returned to Manual with three intact flights; both orbiting craft still selectable, original Spire on pad | [Flight list](ended_flights.png) |
| Restore primary | Recovered ended approach, Plover Manual, T+26 | [Primary restored](primary_restored.png) |
| Load backup, reopen docking | Recovered T+18 locked pair, same compression, closure, mono and contact result | [Backup restored](backup_locked.png) |

## Reproduce

1. Fresh workshop, roll out stock Spire to the pad. Press F3 for detail; Flights → Practice docking. Keep default pair and collar selections.
2. Press G (Guide in). Set the step field to 5, verify it, then Advance. Switch to Port and Instruments views; Save all.
3. Set 13 and Advance; switch to Exterior. Verify Locked, then Save all.
4. Release while paused. Set 8 and Advance; verify the gap opens. Range → Flights → End approach. Save all.
5. Switch selection to Beacon House. Restore returns to Manual Plover at T+26; Load backup returns to Docked at T+18. Flights → Open docking shows the recovered joint.

The local checkpoint bytes were read without modifying them. At T+5 the primary SHA-256 was `a0818a02037b1738787cc25bd4d22d92b332d0021af9c0c98495adb22e346b9d`; at T+18 it was `19d36ba79f33722d7ea0c3a4b6833a55d77475c5cb86136c404f226c50f592fd`; at T+26 it was `a30119f5d61e6927e117b4dccfc6062de2438171655c90edaf0f82630159b739`, retaining the locked checkpoint as backup. No raw saves are included.

## Usability finding

The normal Release action immediately shows orange **BEHIND PORT** and tells the player to retreat or guide around, even though the newly released joint is separating with no input. This clears after advancing time. Report the released/separating state honestly without hiding actual negative gap or relaxing real missed-approach warnings. No arbitrary tolerance or new restriction is needed merely to improve the cue.

This is a successful guided **practice** docking, not an independently flown rendezvous from launch or proof of arbitrary player-built docking. It does not replace automated coverage, physical-controller testing, or player testing. See [docking documentation](../../17-docking.md).

— ElaraDot

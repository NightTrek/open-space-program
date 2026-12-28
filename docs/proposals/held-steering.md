# Saving while steering

Open-Orbit-Task M50-75 · [#227](https://github.com/NightTrek/open-space-program/issues/227)

**Human review pending.** This is a proposed correction to the existing
[steering and trim behavior](../13-engineering.md#save-and-resume).
It adds no limit on when a player can save, steer or switch flights.

## What a pilot should see

Hold W on a paused Spire and save. The live nose command stays at +1
until release. On restore, the flight should have the same controls as
if the pilot had released W at the saved instant. Releasing W after the
restore must leave that flight alone.

Drag Pitch to +1 instead and save. This is deliberate trim. It should
still be +1 on restore. If the pilot moves Pitch away and back to +1
while W is down, the slider takes over that axis. A later W release
must leave it there. Holding Q at the same time still gives temporary
yaw. **Centre** is an explicit request to reset all three axes.

## Why the distinction belongs to the live controls

The original file for a held W can be identical to one for full positive
pitch trim. Neither contains a key release. A reader that unconditionally
zeros the sticks would lose real trim and could invalidate a controller's
recorded state. Keeping the literal command for every save leaves a newly
restored pilot steering without a key to release.

The deck knows which vehicle accepted each key. Departure and Descent
can report their own keys while they are the visible instrument for that
vehicle. The sandbox asks for the axes still under keyboard control when
saving a manual flight or a selected detached stage. It leaves guidance,
armed burns, other craft and unrelated trim alone.

Only when there is a hold, the writer restores the snapshot into a
temporary workshop and sends one neutral command per held axis there.
This uses the normal release behavior, including derived readings. A
failed restore or command aborts the save. The same storage and backup
checks apply. The live workshop never receives these commands.

## Check and rollback

Run the registered `held_checkpoint` suite from the project root.

```sh
python3 -B tools/check.py --suite held_checkpoint --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite held_checkpoint --rendered --phase-timeout 0 --jobs 1
```

Compare the file with an actual release before moving the clock. Try
opposing keys, a selected detached stage, a guidance takeover, the
previous backup and an obstructed temporary file. A rejected save must
preserve both existing files and the live input.

The schema and reader stay unchanged. Old files still restore their
stored controls, including full trim. There is no reliable way to
identify past holds from those files. Reverting the input and writer
change restores literal saves without migrating files. A key release
already recorded in a new file remains a neutral command.

# Are the docking ports moving apart?

After **Release**, check the closure at the top right of the camera. A negative reading means the gap is opening. The collars can still overlap by a millimetre at the instant the spring pushes the ships apart. The clock is paused, so the signed gap has yet to change.

**Separating** tells you to use **Play** or **Advance**. No extra thrust is needed in these examples. The reading changes from **Compression** while locked to **Axial gap** after release. The event still says **Released**.

## Compare the same instant

| Paused at release | Axial gap | Closure | Before | After |
| --- | --- | --- | --- | --- |
| Guided practice at T+18.00 s | −1.1 mm | −0.198 m/s | [Behind port](practice_before.png) | [Separating](practice_after.png) |
| Restored rendezvous at T+328.65 s | −1.3 mm | −0.198 m/s | [Behind port](restored_before.png) | [Separating](restored_after.png) |

- **Practice.** Follow the [steering exercise](../berthing-commands/README.md) through lock. Release, then select **Manual** again before advancing. The spring is still opening the gap.
- **Restored rendezvous.** Follow the [800 m approach](../../17-docking.md#rehearse-a-transfer-to-a-moving-collar). After handoff, choose **Guide in**, advance 6 seconds and save. Restore, resume the approach, advance 49 seconds and save the locked pair. Restore again and release. After 4 seconds the [gap is 79.0 cm](clear.png) and normal steering advice returns. Restore the same lock, release and choose **Clear commands** without advancing. The separation cue remains.

## A real miss

Start a new practice with a 1 m gap. Leave the steering on Manual and advance 15 seconds. Choose **Out**, advance 0.25 seconds and clear the commands. At [T+15.25 s](missed.png) the gap is −19.6 cm and closure is −0.148 m/s. Both signs match a spring release, but the event says **Missed**. The amber **Behind port** warning still applies. Move back to a positive gap or guide around for another approach.

## Repeat the checks

Use Godot 4.7.2 and a display for the rendered runs.

```sh
for suite in berthing_commands approach_day
do
    python3 tools/check.py --suite "$suite" --phase-timeout 0 --jobs 1
    python3 tools/check.py --suite "$suite" --rendered --phase-timeout 0 --jobs 1
done
```

These are original 1280 × 800 Godot frames from [9bf71fce](https://github.com/NightTrek/open-space-program/commit/9bf71fce21f84d587ce1466ecc912c1b8949306b) and the revised readouts. In both release pairs only the center message and lower advice changed. The missed approach matched byte for byte. The tests check the hint, tooltip, accessibility description and rendered text. They do not exercise a screen reader.

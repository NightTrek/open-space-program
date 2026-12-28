# Which workshop survives a held Save shortcut?

Choose **Load backup** after a single held Ctrl+S. On the [parent of #318](https://github.com/NightTrek/open-space-program/commit/5df4c3214b85917d532a706c106848726de59422) both Save slots contained the guided flight. On the [merged build](https://github.com/NightTrek/open-space-program/commit/2b0a818e47b28fed1a051e2c1b9abe3aa66eb6ec) the backup still opened the manual workshop. **Restore** opened the guided flight in both runs.

| Parent after Load backup | Merged after Load backup |
| --- | --- |
| ![Backup restored to Vertical departure with the manual workshop lost](before-backup.png) | ![Backup restored to Manual with Guide available again](after-backup.png) |

Read the pilot state above the 150 km field. The gold **Backup restored** notice alone cannot tell you which workshop opened.

## Follow the five steps

Use a disposable profile. These steps intentionally rotate the two Save slots. All captures show the production game on the pad at tick zero.

| Step | Parent | Merged |
| --- | --- | --- |
| Fly Spire, press F3 and choose Save all | [Manual](manual.png) | [Manual](manual.png) |
| Choose Guide to orbit and pause immediately | [Vertical departure](guide.png) | [Vertical departure](guide.png) |
| Hold Ctrl+S for about 1.8 s, then release S and Ctrl | [19 Save commands](guide.png) | [1 Save command](guide.png) |
| Choose Load backup | [Vertical departure](before-backup.png) | [Manual](after-backup.png) |
| Choose Restore | [Vertical departure](restore.png) | [Vertical departure](restore.png) |

The shortcut count comes from the navigation action signal. The observer checked both stored records after the hold and compared the loaded sessions with the original manual and guided snapshots. This measures dispatched commands and the final files. It cannot establish the outcome of every intermediate disk write.

## Match the recordings

* [Inputs](inputs.csv) lists all 32 keyboard events per build. With Ctrl held, both runs delivered 19 ordinary S downs in one engine frame, ten marked echoes and one S up.
* [States](states.csv) records the pilot, frame, simulation tick and SHA-256 of the two files and each PNG. The original manual file begins with digest `4d67fdcc`. The guided file begins with `9ec821f2`. Only the backup held different bytes after the shortcut. An empty backup digest means no backup existed yet. Ten unedited 1280 × 800 viewport captures produced five distinct PNGs, so identical frames share a link.
* [Trials](trials.csv) lists the paired experiment and two earlier sets of six controls. Those controls use [#314](https://github.com/NightTrek/open-space-program/commit/b05523ada001d1576463619f89d8410506c81423) and #318. In each set, two deliberate S taps with Ctrl held triggered **two** saves and the backup contained the guided flight. A single short tap, prompt delivery or disabling repeat produced one save. The two delayed holds on #318 each produced one save.

## Input method

Godot 4.7.2 stable on Linux ran fresh Spire scenes on an isolated X11 display. The fixture used viewport events for buttons and F3. XTest sent Ctrl and S to the game window. X11 repeat was set to a 660 ms delay and 25 Hz. In the paired runs the fixture paused game input dispatch for about 1.4 s of the 1.8 s hold. A responsive game can receive only ordinary echoes after the first down and never reproduce the old failure.

In the separate controls, a short press lasted about 50 ms. The two-tap trial had a 60 ms gap. Both taps reached the game in the same frame. The driver columns in the table measure elapsed time to resume dispatch and to finish the trial. They include the wait after short inputs. The timings describe the test setup. Physical keyboards, window switching and other backends were outside this experiment.

The [regression suite](../../../tests/sandbox/save_repeat.gd) exercises the game through viewport input. Run it twice, adding `--rendered` for the second pass on a display. It does not require XTest or reproduce the native event timing.

```sh
python3 -B tools/check.py --suite save_repeat --phase-timeout 0 --jobs 1
```

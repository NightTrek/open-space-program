# What happens when you release Cancel?

[Watch the 40-second comparison](Open-Orbit-Descent.mp4) · [Captions](Open-Orbit-Descent.vtt) · [SRT](Open-Orbit-Descent.srt) · [Frame and input table](descent-inputs.csv)

In Descent, **Arm** and **Cancel burns** share a button. A pilot can take
manual control with **W** while pressing Cancel. The button then reads
**Arm**. Completing the old press used to arm the draft again.
[#292](https://github.com/NightTrek/open-space-program/pull/292) retires
that press. A fresh click or Enter still arms the draft.

Each row links to two full-size Godot frames. The times mark the release
in the video. The simulation stays paused at **T+9.75 s** throughout.

| Release to watch | Before | After |
| --- | --- | --- |
| Hold W, arm with a click, release W | [2.833 s · Draft](before-release.png) | [7.333 s · Armed](after-release.png) |
| Hold the mouse on Cancel, press W, release the mouse | [12.917 s · Armed](before-pointer.png) | [20.667 s · Draft](after-pointer.png) |
| Hold Enter on Cancel, press W, release Enter | [28.417 s · Armed](before-enter.png) | [36.167 s · Draft](after-enter.png) |

In the first pair, look at **Control** and **Burn queue** together. The
revised flight keeps the pitch value from the instant of arming, +1,
while the burn owns control. No simulation step follows in this clip.

In the other two pairs, keep W down for 30 more frames after releasing
Cancel. The old build arms the burn for those 1.25 seconds of playback.
Releasing W then returns it to Draft. Both builds now show Draft and zero
pitch, but the old log has two extra entries, *Maneuvers armed* and
*Manual control*. A deliberate new click at **23.292 s** or Enter release
at **38.792 s** arms the revised build once.

## Repeat with Spire

Use separate disposable profiles for
[the parent](https://github.com/NightTrek/open-space-program/commit/5fcac5463723da260ff2a532825dba19bc6f199c)
and [the merge](https://github.com/NightTrek/open-space-program/commit/b5529932b7152545da13d53287b0639a564104a5).
Start a new sandbox in each.

1. Press F2. Choose the second launch site, on Skein. Select **Roll out**
   with stock Spire.
2. Press F3 for the detailed deck. Stage, select **Full**, enter 0.75
   seconds and choose **Advance**. Select **Cut** and advance 9 seconds.
3. Press L for **Surface guidance**. Select **Rehearse**, wait for the
   proposal, then select **Use burns**. Choose **Save all** with one burn
   in Draft.
4. Choose **Restore** and press L before each trial. Check for
   **T+00:00:09.75**, **Draft** and a fuel reading of 25,615.4 kg.
   Try the first row above.
5. For each Cancel trial, first arm with the chosen device. Keep the
   pointer over the same button, or use Tab to focus it and stay on the
   keyboard. Hold Cancel, press W, release Cancel, release W, then make
   one fresh activation.

## Check the recording

Godot 4.7.2 ran the production scene at 1280 × 800 on private Linux X11
displays with Mesa llvmpipe. Input events were sent to the Godot viewport.
A recording cursor follows the mouse coordinates and turns gold on press.
The keyboard trial uses the game's focus outline. The extra strip above
the window reads the actual inputs, control owner, queue and pitch.

Both revisions received the same 211 input edges and pointer movements,
including setup. Each of the six clips starts from the same saved workshop
at tick 1170. The first comparison uses 108 frames per side and each
later one uses 186. Count from frame zero at 24 frames per second. In
the CSV, `presses` counts button activations since restoring the draft.
The stills were decoded directly from the lossless captures. They show the
first rendered frame of each release.

Run the registered regression from the merged tree. The second command
needs a display. To see the original failures in a separate parent checkout,
copy only [the test](../../../tests/descent/descent_arm.gd) and
[its registration](../../../tests/suites/descent/descent_arm.json) from
the merge.

```sh
python3 -B tools/check.py --suite descent_arm --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite descent_arm --rendered --phase-timeout 0 --jobs 1
```

The suite covers the held-key release, the interrupted mouse gesture and
a deliberate re-arm. The recording also shows the Enter gesture. This
comparison does not exercise physical devices or a change of application
focus.

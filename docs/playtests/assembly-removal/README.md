# Remove the assembly named in the dialog

[M50-170 · #483](https://github.com/NightTrek/open-space-program/issues/483) · Godot 4.7.2 · Linux X11 · 1280 × 800

The [dialog](prompt.png) names **#1 QZ1**. Behind it, the search reads
`QZ` and the preview shows **#2 QZ2**. Read the removal receipt at the
upper right and the remaining ID under **Collection**. The number next
to **Current branch** identifies a part.

| Same input | After Remove assembly | After Save all and Restore |
| --- | --- | --- |
| [Original](https://github.com/NightTrek/open-space-program/commit/6ffbb5db5568833ae62d0713b9376ebdc70024bd) | [Removed #2](before.png) | [Only #1 remains](before-restore.png) |
| With the fix | [Removed #1](after.png) | [Only #2 remains](after-restore.png) |

## Reproduce with disposable designs

1. Start a fresh workshop in a disposable profile. Press **F2**. Save
   Spire with **Save design**. Switch to **Aircraft bay**, save Swift,
   then switch back to **Vertical bay**.
2. With Cask (#6) selected, choose **Library → Assemblies**. Name the
   branch `QZ1` and click **Save branch**. Return to the bay. Select
   Drum (#3) and save its branch as `QZ2`. Reselect Cask and reopen
   Assemblies.
3. Search for `QZ1`. Press End, then Shift+Left to select the digit.
   With the pointer over **Remove…**, press Delete and click. Wait for
   the search to settle. If the dialog names **#1 QZ1**, press Tab,
   then Enter to confirm. If it names **#2 QZ2**, choose **Keep
   assembly**. Both entries remain. Retry this step or use the
   registered test below for exact timing.
4. After confirming a removal, check the receipt and remaining ID,
   then click **Save all**. Under **Current branch**, click **Cask**
   to expose the name field. Enter `EXTRA` and click **Save branch**.
   Choose **‹ Assembly**, switch to **Aircraft bay** and click
   **Restore** without saving again.
5. Check that Spire is active again and both vehicles are intact.
   Reopen Assemblies and select the only remaining entry. With the
   fix, removing **#1 QZ1** leaves **#2 QZ2**. The unsaved `EXTRA`
   branch should be gone.

The failing replay injected Delete and both mouse edges in **one frame**.
It waited for the search to settle before pressing Tab and Enter. This
timing is synthetic. In a separate run the click came one frame later.
[The dialog then named #2](delayed.png). In that control I confirmed
removal of #2, leaving #1 on both builds. I did not reproduce a redirect
at ordinary input speed.

## Interrupt a confirmation with F1

Repeat steps 1 and 2 in another disposable profile. Click **Save all**.
Leave Search empty. Select **#2 QZ2**, click **Remove…** and check
the number and name in the dialog. Press Tab to focus **Remove assembly**.
Hold the left mouse button on it, press F1 to open Flight centre,
then press F1 to return while still holding the button.

| Original before mouse-up | With the fix before mouse-up |
| --- | --- |
| [The receipt already says #2 was removed](return-before.png) | [The prompt still names #2 and both entries remain](return-after.png) |

Release the mouse. Both entries should remain and the dialog should
still have focus. Press Enter deliberately to remove only #2.
The registered test uses Enter for the final confirmation. The separate
window-input replay also tried a fresh click after returning while held.
It checked the saved bytes, flight state and active design.
The original failed 12 of 66 headless and 12 of 71 rendered checks.
The fix passed both runs.

## Repeat the regression

```sh
python3 -B tools/check.py --suite assembly_removal --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite assembly_removal --rendered --jobs 1 --phase-timeout 0
```

The registered test failed 24 of 164 checks on the original build in
each mode. All 164 passed with the fix. It also checks a
replacement with the same ID and name but a disabled motor, a missing
entry, a fresh review after cancellation and closing the dialog before
the delayed edit arrives. If the filter leaves no matches, Escape
returns focus to Search.

The separate toolbar replay used an unused slot for each run. It read
the saved workshop through the game’s checkpoint reader and compared
the restored session with that snapshot. The original saved the wrong
removal faithfully. The bytes stayed unchanged during Restore. The
fix passed 70 headless and 80 rendered checks. The original failed six
in each mode, all in the same-frame case.

An earlier comparison of the delayed Restore frames found 1,608 different
pixels in the temporary workshop notice. I kept the immediate state
checks and added one check per route for the notice to finish before
capturing the restored shelf. The prompt in the rapid case and all four
delayed frames then matched byte for byte. Only the rapid receipt, saved
state and restored shelf differed between builds.

This is a same-process restore. It does not test a cold start or a
write interruption.

AI assistance was used for implementation, testing and this playtest.

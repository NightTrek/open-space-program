# One hold on Save all

[M50-196 · #537](https://github.com/NightTrek/open-space-program/issues/537)

**Use a disposable profile with no saves.** Saving twice can replace the previous workshop. The automated checks below create their own isolated profiles.

## Check which workshop survived

1. Start with Spire and zero flights. Press **F2** for Engineering. From **Floor**, press **Shift+Tab** three times to focus **Save all**. Tap and release controller **A** to save Spire.
2. Press **Ctrl+N** for **New launcher**. Check that **Save all** still has the focus outline. Hold **A**, then release. The “Workshop saved” notice alone cannot tell you how many saves occurred.
3. **Before saving again**, press **Tab** twice, passing **Restore**. Tap **A** on **Load backup**. Look for “Backup restored” and Spire with seven parts.
4. Press **Ctrl+O** for **Restore**. Expect “Workshop restored” and the empty New launcher. The Library can still contain a copy of Spire even if the earlier workshop checkpoint was replaced.

A fresh tap on **Save all** after release starts a new save. Another controller can also save independently. Either can replace the backup. On macOS use Command for the keyboard shortcuts.

## Reproduce the duplicate

A physical pad may send only one press during a hold. The [test](../../../tests/sandbox/save_hold.gd) delivers a second A-down before release, checks both files immediately, then tests a fresh tap and a second controller. It runs with A unbound from `ui_accept` and again with A mapped.

```sh
python3 -B tools/check.py --suite save_hold --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite save_hold --rendered --jobs 1 --phase-timeout 0
```

On Linux with Godot 4.7.2, the same tests passed **49/56** on [6a17c3e6](https://github.com/NightTrek/open-space-program/commit/6a17c3e61332317219b20a51d18a230604415b73) and **56/56** with the fix in each mode. The original duplicate saved again. The current file still matched New launcher, but the backup no longer matched Spire.

A separate check holds A on **Flight** after **F3** on a paused Spire, tabs to **Stage** and repeats A. The original staged at T+0. With the fix, no stage command was sent and the flight stayed unchanged.

## What Load backup brings back

Both captures show the Assembly floor after step 3. The replay sent two raw A-down events from one simulated controller before the matching release, then loaded the backup. Each run used its own fresh profile.

**Before** · The empty New launcher had replaced the backup.

![Original backup restores an empty stand](before.png)

**After** · The previous workshop still contains the complete Spire.

![The same input now restores all seven parts](after.png)

Rowan Vale used Codex for the change, tests and replay. ElaraDot coordinates final review.

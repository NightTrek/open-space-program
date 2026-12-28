# Keep the last readable checkpoint

**Proposed for human review · M56-01.** This is a local file handling correction for workshop and program saves. The save formats, public read and write signatures, domain validators and recovery controls stay the same.

This implements the existing [SAVE-01 rotation contract](../09-architecture.md#save-01--safe-restoration) and [M6-12](../../tasks/vehicle/m6-12.json). It adds no file size or retry limit. The [reported case](https://github.com/NightTrek/open-space-program/issues/56) is independent of keyboard repeat. The fix protects one write from a failed read. Separate successful saves can still rotate the backup.

## What went wrong

Take a saved Swift (A), an older Dart backup (B) and a new flight (C). The old writer validated C and then passed the result of reading A to the workshop validator. A failed open returned the same null value as a broken document. The writer returned success with C and B. The last good flight A was lost.

On Linux with Godot 4.7.2, denying read access to a disposable A while keeping the directory writable reproduced this with the ordinary workshop writer. The file was visible to the existence check. Opening it for reading failed. The corrected writer reported failure with both files unchanged. Restoring access and retrying published C with A as its backup.

## Proposed behavior

1. Write, flush and close the candidate. Confirm the storage result, read it back completely, check the exact UTF-8 bytes and validate the decoded candidate once.
2. Check for an existing slot and open it independently. A first save can proceed if the slot was absent and the open reported file not found. If a known primary cannot be opened, stop. Also stop if the handle reports an error, returns fewer bytes than measured or changes length during the read.
3. A complete read can contain empty, malformed or semantically invalid data. Retain the existing recovery behavior of replacing that primary while leaving the backup alone.
4. For a valid primary, copy the original bytes into backup staging. Read the staged copy back and compare the bytes before replacing the backup. This preserves legacy formatting and catches a copy that reports success with different data.
5. Rename the verified candidate over the primary. A failure returns false to the existing caller. Temporary files can remain for the next attempt to overwrite.

Public reads retain their previous null result for both transport and decoding failures. Only the writer needs the extra information. The adapter now reads the candidate once and checks a staged backup once when rotating. The read helper temporarily holds file bytes in memory.

## Boundaries

This assumes one writer, ordinary separate local files, accurate length and open error reporting, and filesystem support for replacement by rename. The existence probe and open cannot disprove a false report that the file is absent. A same-length concurrent edit or a filesystem alias can defeat these checks. Platform behavior on Windows and macOS needs confirmation.

Each rename publishes one file. The two renames are separate operations. If the backup rename succeeds and the primary rename fails, both published files may contain A. This preserves the latest known good checkpoint. A reported read failure happens before either rename and preserves both A and B. Readback checks what the filesystem returns now. They cannot establish durable media writes after a crash. A fully readable, unsupported generation still follows the domain validator's existing invalid-data behavior. Changing that behavior or a player notice is outside this proposal.

Leaving rotation unchanged allows a successful save to discard the last valid workshop. Rejecting every malformed primary would also prevent players from replacing a completely read, broken file. Retaining the distinction preserves that recovery path. To undo the adapter change, revert the read and rotation changes together and repeat the failure test on disposable data. That would restore the data-loss risk.

## Desktop behavior

Godot 4.7.2 maps a missing ordinary file to `ERR_FILE_NOT_FOUND` on [Windows](https://github.com/godotengine/godot/blob/ed1daf0bf001b61586d9930840f2f1394092c079/drivers/windows/file_access_windows.cpp#L218-L229) and [Unix](https://github.com/godotengine/godot/blob/ed1daf0bf001b61586d9930840f2f1394092c079/drivers/unix/file_access_unix.cpp#L169-L183). [macOS](https://github.com/godotengine/godot/blob/ed1daf0bf001b61586d9930840f2f1394092c079/platform/macos/os_macos.mm#L224-L229) inherits the Unix file reader. A known file whose open fails stays protected regardless of the error code. A directory can also report no regular file but fails to open, so the error check matters.

The ordinary [Unix replacement](https://github.com/godotengine/godot/blob/ed1daf0bf001b61586d9930840f2f1394092c079/drivers/unix/dir_access_unix.cpp#L420-L430) uses the system rename on one filesystem. [Windows replacement](https://github.com/godotengine/godot/blob/ed1daf0bf001b61586d9930840f2f1394092c079/drivers/windows/dir_access_windows.cpp#L339-L347) can remove an existing destination before moving the staged file. If the primary move then fails, the backup can be the only published copy of A. Use **Load backup** when the primary is unavailable. The atomic replacement model covers only filesystems and operations with that guarantee. Inspect the native [desktop preview](../desktop.md) results separately from source checks.

## Reproduce

Run `python3 -B tools/check.py --suite primary_read --phase-timeout 0`. The test uses disposable files, the real two domain validators and a private read opener. It redirects a selected open to an absent sibling, or shifts a real handle by one byte so the measured read reaches EOF early. One primary loses a leading tab and still parses. Another loses the opening brace and becomes invalid. Both reads are incomplete. A separate first-save check injects a missing handle without a file-not-found report. The staged copy test swaps the tab for a space while keeping its length and validity. A directory obstructs a real candidate write in another case. Verify refusal, exact preservation, successful retry, recovery after complete bad data and a historical program archive. The existing `range_records`, `restoration`, `program` and `sandbox_day` suites exercise ordinary saves across both callers.

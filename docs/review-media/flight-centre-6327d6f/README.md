# Launch Swift from Flight centre

[Watch the 41-second comparison](flight-centre.mp4) · [Read the transcript](flight-centre.vtt) · [Download checksums](SHA256SUMS)

Both recordings begin with the same Spire vehicle paused on its pad at T+0, with its flight map open and the Pilot camera selected underneath. Each starts in a separate clean profile. The goal is to fly Swift while leaving Spire on the assembly bench.

| Video time | Action and result |
| --- | --- |
| 00:00 | On [b1b994e](https://github.com/NightTrek/open-space-program/commit/b1b994e808e8d87f6d4f1afd579d359d6c387ae6), press F1. The next launch site is a label. Open the aircraft bay and roll out Swift. Swift replaces Spire on the bench and inherits Pilot view. |
| 00:13.29 | Repeat in the [#251 preview](https://github.com/NightTrek/open-space-program/pull/251). Press F1 and Tab to Launch from Vela. Press Enter to open the chooser. |
| 00:21.25 | Tab to Swift. The focus ring moves while the check mark stays on Spire. Press Enter to preview Swift. There is still just one flight. |
| 00:25.96 | Escape returns focus to Launch. F1 brings back the original paused Spire map. The complete session still matches the starting snapshot. |
| 00:31.17 | Reopen the chooser and select Swift. Tab to Roll out and press Enter once. |
| 00:38.50 | Swift is paused on the runway in Chase view. Spire remains flight 01 and is still on the bench. |

## What was verified

Godot 4.7.2 rendered the configured sandbox scene on Linux. A scripted driver used viewport input, with keyboard navigation on the preview side. The earlier route uses a pointer for Roll out. Both runs ended with the same two flight records, and neither advanced simulation time. The baseline passed 19 assertions and the preview passed 37. These checks cover keyboard focus and the Godot accessibility labels. They do not measure screen reader announcements or physical controller behavior.

The preview combines [6327d6f](https://github.com/NightTrek/open-space-program/commit/6327d6fea7cd9e6850d1b55a769eb2055458fd4d) with the baseline and [#250](https://github.com/NightTrek/open-space-program/pull/250). I compared the recorded tree against the [#251 test merge](https://github.com/NightTrek/open-space-program/commit/d0186fe88ef9ba48328b6e6e2e98e75430ae4598). Only two assembly-floor test files differ. All game files match. The local capture revision was `44906c3b87232aaf36e343d1e6420117e546aa27`.

The film contains all 984 native 1280 × 800 frames at 24 fps with 16 timed captions outside the viewport. It is silent. The paused map route does not exercise a pending edit in the launch-site form. See [the separate reproduction](https://github.com/NightTrek/open-space-program/issues/215#issuecomment-8132433665).

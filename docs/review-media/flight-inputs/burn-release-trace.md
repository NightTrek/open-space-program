# Burns Play replay for #262

Each cell gives the Play signal count for this trial, clock rate and T+ seconds. Frames restart at zero for each build. Frame 216 is the end boundary.

| Frame | Event | Before | With #262 |
| ---: | --- | --- | --- |
| 0 | Open Burns | 0 / 0× / 2.000 | 0 / 0× / 2.000 |
| 30 | Hold Play | 0 / 0× / 2.000 | 0 / 0× / 2.000 |
| 54 | Escape while held | 1 / 1× / 2.000 | 0 / 0× / 2.000 |
| 78 | Before release | 1 / 1× / 3.000 | 0 / 0× / 2.000 |
| 78 | After release | 1 / 1× / 3.000 | 0 / 0× / 2.000 |
| 108 | After 54 frames | 1 / 1× / 4.250 | 0 / 0× / 2.000 |
| 114 | Restore and reopen | 0 / 0× / 2.000 | 0 / 0× / 2.000 |
| 143 | Hold Play | 0 / 0× / 2.000 | 0 / 0× / 2.000 |
| 162 | Release on Play | 1 / 1× / 2.000 | 1 / 1× / 2.000 |
| 216 | After 54 frames | 1 / 1× / 4.250 | 1 / 1× / 4.250 |

Before the fix, the hidden Play button emitted its signal during Escape, before the next simulation tick. Mouse-up added no signal. With #262 the saved flight stayed paused and unchanged. In both builds a deliberate release over visible Play emitted one signal and started the clock. Stage 1 and the empty, unarmed queue remained unchanged at every sample.

Godot 4.7.2 rendered and headless replays matched on all inputs, signals and sampled values. The CSV keeps full clock precision.

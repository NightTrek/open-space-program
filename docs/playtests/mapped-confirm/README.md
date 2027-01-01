# Keep Stage idle when a menu closes

[M50-192 · #528](https://github.com/NightTrek/open-space-program/issues/528) · Godot 4.7.2 · 1280 × 800

Use a fresh **Spire** for each route. Choose **Roll out** and stay paused at T+0 with zero throttle.

This check needs controller **A** mapped to Godot’s `ui_accept`. The project leaves that mapping to Godot. With it, **Resume flight** waits for release. If pressing A immediately returns to flight, use the automated replay below. Raw A on **Close** and in **Flight centre** is covered separately by [#516](https://github.com/NightTrek/open-space-program/pull/516) and [#527](https://github.com/NightTrek/open-space-program/pull/527).

## Interrupt a press

- **Flight centre** — Press **F1**. Hold A on **Resume flight** and press **F1** again. Repeat on a fresh flight using **Shift+Tab** once to focus the selected **Live fleet** row before holding A.
- **Sensors** — Press **F3**, click **Sensors** and press **Shift+Tab** from **Heat and loads** to **Close**. Hold A and press **Esc**.

Keep A down. Press **Tab** until **Stage 00** on the compact deck or **Stage 0** on the detailed deck has focus. The number should stay at zero through release. A fresh tap should activate stage 0 once and leave stage 1 next. On a separate attempt, a second controller should be able to activate stage 0 while the first still holds A.

## Replay the duplicate press

A physical pad may send only one down per hold. The test temporarily binds A if needed, sends a second down before release through Godot’s input parser and checks binding restoration. Run from the project root. The second command needs a display.

```sh
python3 -B tools/check.py --suite mapped_confirm --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite mapped_confirm --jobs 1 --phase-timeout 0 --rendered
```

On `c886ed3b` with just the new test and suite, 128 of 131 checks passed in each mode. Each failure recorded one premature stage command. With the input fix, all 131 pass in each mode.

- `PROGRAM.mapped_confirm.resume.repeat.activation`
- `PROGRAM.mapped_confirm.row.repeat.activation`
- `PROGRAM.mapped_confirm.close.repeat.activation`

The replay checks the stage request and stage number at button-down. Separate checks compare the release with that observed state, so a premature stage command stays visible as a failure even when release does nothing. These checks use simulated input in a single window. They do not test hardware or switching applications.

AI-assisted implementation, tests and playtest.

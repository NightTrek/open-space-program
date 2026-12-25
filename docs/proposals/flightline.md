# The engineering range

**Pending human review.** This is an independent proving ground for vehicles assembled in three dimensions. The current funds, trade and expedition systems continue to run on the campaign clock. The two clocks never advance each other. Review is open on which hardware, crew and cargo records would have to move together to commission a design into a live campaign.

## Where decisions live

| Owner | Decision |
| --- | --- |
| Workshop | Freeze the current blueprint or copy a flown one to the bench. |
| Runway | Select, retire and advance launches on one range clock. |
| Flight | Route pilot inputs, coordinate the ascent computer, log decisions and keep custody of separated bodies. |
| Craft | Integrate forces, consume propellant, stage and measure contact and temperature. |
| Records | Check a candidate range against its blueprints before adopting any part of it. |
| Flight desk | Translate user input, schedule work and display measurements. |

A launch uses its actual fitted hardware. Every released body inherits the physical state at separation and receives only the remaining interval of the current advance. Following a booster leaves the primary computer active. Released hardware requests restraint on contact. The pilot can change that command. Restraint is a range aid, with its impulse recorded by the body. It does not award a successful recovery.

Stage numbers sort in increasing order and equal numbers fire together. The same stage command lights engines and separates enabled release collars. The physical solver decides whether thrust is available. The stage program cannot replenish a tank. An accepted steering or actuation request from the player takes over from the launch computer. A rejected request or changing thermal instrumentation leaves the program active.

Range playback offers pause, 1×, 5× and 25× and accepts an entered duration. Preset speeds are interface conveniences. The current design starts at 120 Hz. Coast and hold use their analytic models when applicable. The desk starts a jump with 0.125 s of work and adapts using observed cost to spend roughly half a frame on simulation. Slow machines complete the same request over more frames. A player can stop an advance. A save captures completed simulation state, excluding queued display work, camera gestures and intended future acceleration. Restore starts paused.

## Evidence and limitations

A launch stores the design, starting epoch, event history, computer and all body records. Each blueprint part occurs exactly once across the saved bodies. Check for changed part assignments, transforms, mismatched initial fill, missing releases and out-of-order events. A common tick frequency and environment keep fragments in one physical frame. Elapsed time can differ from range time minus launch time by less than a tick due to floating-point accumulation. This is a save consistency check. It does not introduce a time-step estimate into a burn. The exact numeric envelope preserves integers, fractional ticks and measured readings.

The chronology is an observation log. Full causal reconstruction of every manual action is not provided. Independent bodies do not exchange contact forces. The ballistic preview omits thrust, drag and contact. Heat and joint loads are available for inspection. Separate human review would be needed to make them destruction thresholds.

Reproduce interrupted and single-step ascents with `guided_flight`, load invalid checkpoints with `range_records` and `flightline`, and play the six-session trip with `hangar_day`. Reverting the range page leaves the campaign and trainer intact. Keep the reader for the independent workshop file until a replacement is available.

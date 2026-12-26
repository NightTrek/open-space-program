# Following the frame of a flight

**Pending human review.** This is a proposed way for navigation instruments to consume the [dated system](navigation-frames.md). It retains the existing save formats and the current Vela catalogue. The optional planet-authoring demonstration is independent.

## Read the physical observation

The [range](../../core/flightline/runway.gd) publishes `primary_key()` for the focused piece and `primary_id()` for legacy display. An empty key means the piece is unavailable or uses an isolated laboratory environment. Obtain `navigation_frame()` for coordinates relative to the current primary, or pass a complete target key to express the same state relative to another known frame.

```gdscript
var primary := line.primary_key()
var state := line.navigation_frame(receiver_key)
if state:
    var range_m := System.F.norm(state.position_m)
    var age_s: float = state.solved_age_s
    var remainder_s: float = state.pending_s
```

The observation contains three independent identities. `origin` marks the launch world. `primary` identifies the body attracting the piece in the current simulation. `frame` is the origin of the requested coordinates. All keys carry the system and edition. The observation includes the flight ID, piece index, position in metres, velocity in metres per second, date origin, launch epoch and solved age. Keep epoch and age separate during ephemeris sampling. The remaining fraction of a tick is the difference to the range clock. It has not been integrated into the observed pose.

A launch can have multiple moving pieces under different gravity. A picker index can change when a flight retires. Consumers keep the actual flight association while it exists. An assembly ID, display name, numerical mass parameter or pair of radii cannot identify a frame.

## Restore the history

The [reader](../../core/flightline/records.gd) builds a fresh [frame history](../../core/flightline/frame_history.gd) for each flight. It starts with the launch origin. Each separation walks the original branch's ancestry to the containing piece and inherits that piece's active frame at separation. Later gravity crossings belong only to their recorded piece. After replay, every reconstructed frame must agree with the body's physical environment. A broken chain or a contradictory event fails the detached restore. The active session remains intact.

The same transitions update a live history. The tests in [frame ancestry](../../tests/flightline/frames.gd) cover consecutive separations, changes of primary, clocks, detached reads and invalid histories. The system clock and prior generations on disk retain their old interpretation. The physical atlas client supplies explicit keys for every real craft. Standalone legacy tools that build a forecast without a key retain the earlier Vela lookup. Passing an empty key deliberately chooses an isolated conic. A nonempty key must match the complete environment in the selected system.

## Review

Using the event history keeps older records readable. An explicit primary in a future schema could speed loading at the cost of a second value that must agree with history. Review that trade-off, edition migration and shared time origins with the Worlds owner before changing the archive. To withdraw this instrument, disconnect the map client. The existing journal remains sufficient for historical saves.

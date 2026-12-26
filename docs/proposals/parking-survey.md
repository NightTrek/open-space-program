# Comparing transfers between sibling worlds

**Proposal under human review.** [ParkingSurvey](../../core/astrodynamics/parking_survey.gd) is a detached adapter for the existing Vela and Orra tracks. It extends [Survey](../../core/astrodynamics/survey.gd) so the atlas can reuse its timing fields, worker, chart cells and selected-offer port. The moon survey, catalogue, flight and user interface remain unchanged here.

## From flight to an estimate

Prepare a new model from the current craft's state, the absolute range clock in seconds and the active stage reading. A revision should identify the flight, represented tick, hardware, current orders, destination, target altitude and ephemeris. The model copies the numeric data. Changing the course settings or preparing again also invalidates old offers.

```gdscript
const ParkingSurvey = preload("res://core/astrodynamics/parking_survey.gd")
const Capture = preload("res://core/astrodynamics/capture_search.gd")

func compare(model: ParkingSurvey, settings: Dictionary, cancelled: Callable,
		current: Callable, progress: Callable) -> ParkingSurvey.Search.Result:
	var waits := ParkingSurvey.axis(settings.wait_s, settings.step_s, 7)
	var spans := ParkingSurvey.axis(settings.duration_s, settings.stride_s, 5)
	return model.scan(waits, spans, cancelled, false, current, progress)
```

The [stock flight test](../../tests/astrodynamics/parking_spire.gd) calls `prepare(state, clock_s, "orra", 120000.0, drive, revision)`, then `suggest(0.0, 7, 5)`. A caller may replace any field or supply other axis lengths. The model exposes the source as `request.source`, the shared parent as `request.frame` and the target as `request.target.bounds.destination`.

The first wait and departure step define the columns. The first coast and coast step define the rows. All four fields use seconds. Waits are offsets from the last solved vehicle tick. A fractional tick already accrued in flight must precede ignition. The **coast** runs from the measured source-sphere exit to target-sphere entry. The escape duration and approach are solved separately for each path.

| Selected path | Meaning |
| --- | --- |
| `departure_s` | Delay from the represented tick to the initial impulse |
| `escape_duration_s` | Time from that impulse to the physical outward crossing |
| `escape_s` | Delay from the tick to the outward crossing |
| `duration_s` | User-specified central coast from exit to ingress |
| `encounter_s` | Measured delay to the first target crossing |
| `capture_s` | Total delay to target periapsis and the final impulse |
| `departure_mps`, `correction_mps`, `capture_mps` | Magnitudes of the three commanded impulses. The inherited `release_mps` also describes the first impulse |
| `required_mps`, `deficit_mps` | Total ideal velocity change and shortfall against the active stage |

The [parking solver](parking-transfer.md) propagates the actual parking state, rejects intervening encounters, finds the crossing and solves the stellar correction. The adapter independently replays the impulses through the existing forecast. Each cell retains the best replayable option in each direction. The angular momentum of the post-correction central orbit is compared with that of the source planet. An ejection can reverse that pole before the correction, so the subsequent local Lambert branch alone would label some retrograde routes incorrectly.

Use `search(waits, durations, cancelled, earliest, current)` as for moons or `scan` with an additional progress callback. The result uses `Search.Status`, `matches(revision)`, `selected`, `candidates`, `attempted` and `rejected`. Attempts count grid directions. One direction can require several local launch roots and correction iterations. By default cost wins. Passing `earliest = true` ranks by capture delay.

Progress is delivered on the worker thread, starting near the middle of the grid. A callback receives a detached dictionary for each completed cell with `revision`, zero-based `column` and `row`, `completed`, `total`, `status`, `reason` and `paths`. Cell status uses `ParkingTransfer.Status`. The final `ParkingSurvey.Grid.cells` contains those records in completion order. Individual path summaries have no live commands. Transfer progress to the UI through a synchronized queue and discard updates belonging to replaced jobs. The caller can also schedule smaller rectangular searches. A cancelled or stale final result has no candidates, selection or cells.

After checking the revision, `model.offer(path, revision)` returns a fresh three-command estimate with flight-age epochs. An over-budget trajectory remains inspectable on the map with its shortfall. `Trial.prepare` checks the real budget before a rehearsal. Pass the original estimate to [CaptureSearch](capture-search.md) on a fresh isolated copy and inspect the measured trajectory before adoption. A chartable path can miss the altitude or speed tolerance under actual thrust.

## Proposed defaults and evidence

The suggested center comes from the current aligned departure and finite-sphere flight. Proposed horizontal spacing is the parking period divided by eight times the column count. Vertical spacing is the estimated escape duration divided by the row count. When no alignment is available, the fallback starts at the earliest wait and uses a central half-ellipse with one third of its duration spread over the rows. These are editable sampling choices.

The example uses `correction_fraction = 0.5`, five `release_iterations`, a release velocity tolerance of 10⁻⁶ m/s, 64 inner Lambert iterations, a centimetre endpoint tolerance and 0.0001 s ingress tolerance. The model requests both central directions and sets `follow_release = true` to continue each physical ejection. Callers can change those settings, including allowing midcourse reversals. Neither this proposal nor a successful run establishes a gameplay limit.

The guided Spire reached 149971.985 to 150007.848 m around Vela after 420 s with 3710.425 m/s available. In a seven-column, five-row comparison to a 120 km Orra orbit, 65 paths survived out of 70 tested directions. The first cell completed after 0.34 s and the full grid after 17.44 s in one shared-host run. A separate trial took 0.35 s and 14.92 s respectively. The reverse stock Dart comparison from Orra returned 40 paths with a first cell after 0.20 s and a full grid after 14.41 s. Incremental feedback is useful at this resolution. These timings are observations and carry no pass threshold.

The cheapest Spire estimate cost 2003.326 m/s. A nearby example with a successful finite capture used the fourth column and fifth row, with the original field precision. It waited 1944421.283866699 s. Its impulsive escape took 325668.405294363 s and its requested central coast was 8504502.674429376 s. The half-step correction met both unchanged physical criteria. The queue executed all three burns for 2111.964328 m/s and 2024.569761 kg. Its three cutoff records matched the detached traces exactly. After a further 4500 s it orbited Orra at 119964.603 to 119980.073 m. Speed error at cutoff was 0.005102 m/s. The independent final queue and chart agreed within 2 nm in this simulation. That comparison measures reproducibility within the model.

```sh
python3 tools/check.py --phase-timeout 0 --suite parking_sense
python3 tools/check.py --phase-timeout 0 --suite parking_guards
python3 tools/check.py --phase-timeout 0 --suite parking_survey
python3 tools/verify.py --phase-timeout 0 --suite parking_spire
```

## Atlas integration

The proposed atlas control starts at 50 percent and lets a pilot change the time of the correction within the interval from escape to destination entry. At either endpoint there is no distinct interior correction. A transfer with fewer commands or one at a boundary would have different geometry. The two-burn moon workflow and the single-window solver remain available. A new search copies the observation when changing the fraction so previously cancelled workers can finish without observing a concurrent edit. The read-only cost updates stay detached from the active command list.

The final readout uses seconds from the solved vehicle sample. A positive correction too small to show to two decimal places is labeled `<0.01 m/s`. The control's tooltip carries more precision. The worker tests residual fractions of one half and three quarters on a three-burn grid rehearsal when the original capture misses its goal. The [measured comparison](capture-search.md) keeps the baseline whenever it scores better. Omitting these trials restores the original rehearsal path. These settings are provisional sampling choices for review, with no change to physical burn authority.

See the [interactive flight instructions](../25-interplanetary.md), the [instrument regression](../../tests/astrodynamics/parking_ui.gd) and the [four-session test](../../tests/astrodynamics/parking_day.gd).

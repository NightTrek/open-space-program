# Cairn research lab

**Pending human review.** This optional example implements evidence and forecasts for [GAME-03](../06-campaign.md). Flights, departures, trade, field work and ordinary radio observations remain unrestricted. Publications grant no credits and never consume cargo or samples. The lab proposes no flight qualification requirement. A future automatic launch procedure or a real wind force would need separate review. Compare a manual flight with the same flight timed to the predicted lull before considering either. Keep unrestricted flight or remove the lab page to undo the experiment. Preserve its journal when disabling the page.

## First flight

1. Select a carrier on the deck. Use **Record wind**, advance 60 seconds, record another reading and advance another 60 seconds. Keep the antenna, science load and radio powered. Relay shows the actual route and transmission progress.
2. **Curate all** adds received data to the collection. Select **Cairn wind clock** and publish. The graph switches from recent measurements to a one-cycle forecast. The marker gives the next estimated zero crossing. Timing uncertainty comes from the readings.
3. **Jump to next lull** advances the common clock. Launch from Flight, advance about a second and record wind while airborne. After reception, curate the reading and select **Flight through a lull**. The report compares measured and predicted values. Try another crossing if the test falls outside the measured interval.
4. **View publication** opens its journal entry. Follow each citation to the source, method, flight and location. A duplicate command cannot award a second paper. Fresh readings can answer other questions.

## Investigations

| Topic | What the example demonstrates |
| --- | --- |
| Wind clock | Two or more calibrated Vela readings determine a wave's amplitude and phase. A separation of zero or any multiple of half a period leaves the second component undetermined. A minute is a suggested interval. |
| Flight trial | A subsequent in-atmosphere reading overlaps a predicted zero within the forecast's standard uncertainty. The measured residual must agree within the combined standard uncertainty. This marks the forecast as flight tested and reports its observed error. |
| High pass | A verified radio source reports a carrier at or above the top of Vela's atmosphere or flying above Skein or Orra. A single high point does not establish a stable orbit. |
| Eclipse | Calibrated sunlit and shaded readings at one body yield a measured change in incident flux. |
| Relief | A received Brine Cut report matches an attributed survey by index, carrier, epoch, coordinates, elevation, slope and method. Anonymous historical surveys remain in the site archive. |
| Stone | A safe Vela landing makes a returned specimen available. The returning flight and deposit must match physical custody and site extraction mass. A radio message mentioning a core cannot substitute for the specimen. |
| Atlas | Curate a field report and a returned core, or two distinct returned cores. A specimen can support several questions without leaving its carrier. |

These are demonstrations of what each finding means. Flight access and spending do not depend on these proofs. Crediting unverified observations, requiring a fixed interval or making qualifications mandatory would change the experiment. A player can skip the lab entirely. Test the alternatives by repeating a launch without a science instrument, transmitting an anonymous survey and replaying a known core ID.

## Physical assumptions for review

The vane reads a synthetic near-ground crosswind at Cairn from a Vela carrier. The example uses campaign seconds, a 720 s period and cosine and sine coefficients of 3 and 4 m/s. These values put a measurable lull within the example battery life. The wind does not alter vehicle dynamics or aircraft weather. The photometer uses the relay eclipse model and inverse-square dilution from a provisional 1,300 W/m² at Vela's stellar orbit. The altimeter measures radial height above the current primary's reference radius in meters. Carrier positions and lighting inherit the approximations in [telemetry](relay.md).

Quick, Survey and Fine are interchangeable calibration examples. The default Survey mode matches the existing 65,536 byte radio example. They average 256, 4,096 and 16,384 samples respectively, at 16 bytes each. A finer setting transmits more data and takes longer. Per-sample scales are 4 m/s for wind, 64 W/m² for flux and 16 m for height. Divide by the square root of the sample count for the assigned standard uncertainty. Round to that resolution without injecting random noise. The science load needs its configured power for a calibrated recording. Unpowered generic observations can still be logged in Relay. There is no separate per-sample energy charge.

A weighted least squares fit estimates both components using an orthogonalized basis and weights of inverse variance. The chart plots the fitted mean and its standard uncertainty. A zero crossing occurs every half period. Its displayed timing uncertainty is the angle subtended by one standard uncertainty at the fitted amplitude divided by angular frequency. Near-aligned measurements can give wide uncertainties. The model describes this authored signal and is not a forecast of stochastic weather. Published coefficients derive from the cited records at publication time. Later observations leave that report intact.

## Host contract and persistence

Create one instance of `core/research/research.gd` per fleet. Expose `world.research`, `network`, `ships`, `sorties`, `site`, `clock_s`, `selected` and `pod_tag(index)`. The host refreshes the network and forwards `world.study(kind, args)` synchronously to `research.submit(world, kind, args)`. The result includes `ok`, `id` and `reason`. The Control in `client/research/lab.gd` accepts `present(world)` and emits `navigate(page)`, `message(text)` and `jump(seconds)`. The fleet owns every clock change.

| Command | Argument array |
| --- | --- |
| record | One of `wind`, `light`, `height` |
| profile | One of `quick`, `survey`, `fine` |
| curate | One evidence ID |
| curate_all | Empty |
| publish | One of `forecast`, `trial`, `orbit`, `eclipse`, `terrain`, `core`, `atlas` |

`research.inspect(world)` returns a detached view including shelf, journal, projects, station, model and next lull. Previewing never advances the fleet. Only the record command enqueues an observation. Reserve `instrument/N` IDs for calibrated recordings and `field/N` for newly attributed site surveys. A physical core has a separate `core/flight-N/deposit` identity. A repeated sensor, profile, flight and acquisition epoch returns its original packet. All accepted changes have ordered serials. The interface pages over the complete collection and history.

Store `research.snapshot()` beside the fleet network using full-precision JSON. Restore with `research.restore(data, network, site, sorties, ships, epoch_s)` against validated candidate objects before committing the fleet. Older fleets can initialize an empty lab. Reject loss of an existing journal when calibrated packets exist. Receipt order, calibration, source data, transport, curation and citations are rechecked in a temporary journal. Derived fit coefficients are recomputed because JSON can round small variances. Historical recovery records preserve the touchdown tick, impact speed and cumulative fuel burn so a subsequent launch does not erase the discovery. The current vessel can bound those records but cannot independently prove every past touchdown. These consistency checks do not authenticate a completely fabricated history.

Run `godot --headless -s tests/research.gd` and `godot --headless -s tests/research_ui.gd`. The second script also accepts `-- --preview` on a display for rendered captures. With the full campaign host, run `godot --headless -s tests/lab_integration.gd` to launch through a predicted lull, complete a Skein delivery, return with a specimen and verify the fleet archive throughout.

# Faster checks for independent contributors

**Pending human review.** This change preserves the full test selection, save and restore sequences, CI invocation, watchdog defaults and benchmark workload. It introduces no timing gate, worker quota or requirement to keep old evidence.

## What took the time

One completed integration run used a single worker for 204 Godot processes grouped into 117 journeys. The headless phases took 2,975 seconds in total. Software-rendered phases took 5,602 seconds. The Python checks in each invocation took 15 to 17 seconds. The desktop export is a separate workflow step. Repeating the Python checks accounted for less than 1% of the two runs.

Across those journeys the most expensive rendered chain lasted 363 seconds. A replay of the recorded durations with four workers finishes in 1,486 seconds in registry order and 1,403 seconds when the longest journeys start first. These are scheduling estimates. They assume each phase keeps its original duration under contention. Actual runs sharing a renderer or a CPU quota can take longer. A separate two-journey test verified that reordering submission preserved all 80 case records in the same report order.

## Choosing a schedule

Keep using the ordinary commands in [the verification guide](../10-verification.md). A contributor with a previous report can also run the following from the checkout.

```sh
python3 tools/check.py --jobs 2 --timings reports/checks.json --report reports/local-checks.json
python3 tools/check.py --rendered --jobs 2 --timings reports/rendered.json --report reports/local-rendered.json
```

Choose the worker count for available CPU, graphics memory and other jobs. A rendered run requires a display. Different concurrent invocations can use distinct report paths to keep their outputs separate. The existing `--phase-timeout 0` option disables the watchdog for a slow or heavily shared machine.

- The new `--timings` option changes submission order only when more than one worker is requested. Every selected phase runs in a fresh Godot process. All phases in one journey use their own shared save profile in declaration order. The report retains registry order.
- A timing file can be a previous local report or a downloaded report from a compatible hosted run. The runner reads finite, nonnegative durations for registered phases. It ignores hints if the report is unavailable, linked, malformed, incomplete for the selection, failed, or from a different registry, engine build or render mode. The normal schedule remains available. No paths inside the timing file are opened.
- The worker queue sums phase durations for each journey. Longer estimated journeys go first. Ties retain their registry order. Shard assignment stays deterministic and independent of local timing files. A worker can use a full report to rank the journeys in its shard.
- Prior case results, images and benchmark records never substitute for current results. To assemble completed shards, use the existing [offline combination procedure](suites.md). Check that all artifacts belong to the same reviewed source revision and workflow run. The manifest digest identifies the declarations. It cannot authenticate the application source or the producer.

## What each run shares

Each rendered invocation creates one disposable Mesa shader cache. Supported drivers may reuse compiled shaders across journeys in that invocation. Each journey still receives a private home, game data, configuration, ordinary cache and temporary directory. The runner passes through executable search paths, locale and display settings. Contributors' other shell variables stay outside child game profiles. Existing Mesa cache disablement is respected. The berth workload runs after the other phases with an independent, cold profile.

The rendered worker reuses its source view. It creates a new `res://reports/` directory for every journey, collects that journey's declared images, and discards all remaining captures before another journey starts. This protects a missing capture against an accidental image of the same name left by a different test. Project source is treated as immutable. Game tests execute code and still need normal review.

One local source view copied 21,516 bytes and used nine directory links. With directory links disabled, the same view copied about 29.6 MiB once per active worker. The project view excludes the checkout's existing `build/` and `reports/`. Allow additional space for the live game profiles, driver cache and new images. A rendered benchmark builds its own view after the worker views have been discarded.

## Evidence and limits

The rendered `site_displays` test ran five times on Godot 4.7.2 with software rendering and two llvmpipe threads. Each invocation had a separate project and home. Invocations two, three and five shared a fresh Mesa cache. The others each had a new cache. Each passed all 31 checks. CPU time is the change in child process user and system time across each invocation, measured on Linux. Three cold starts used 9.54 to 11.35 CPU seconds with a median of 10.08. Two warmed starts used 6.51 and 7.10 CPU seconds. This is roughly 32% less process CPU time on that fixture. Wall time varied with other active runs. These results do not predict a full-suite speedup or performance on another graphics driver.

A two-worker run of the aircraft art and research instrument journeys passed 111 checks. It preserved eight project captures and eight profile previews. The five-process dispatch journey passed 59 checks and published eight captures. All 24 image files matched their recorded byte counts and hashes. These focused results cover isolation and save continuity.

The existing test protocol expects one `DONE N` after the cases. A contradictory marker or additional case after completion now fails explicitly. Malformed records and timeouts preserve any readable failed assertions. A timeout still fails even if the script printed a completion line first.

Run `python3 tools/test_check.py` for the worker isolation, timing fallback, reporting and fault tests. The `dispatch` journey exercises five successive process launches. The `bench` suite checks the independently measured workload. The ordinary full commands remain the integration evidence.

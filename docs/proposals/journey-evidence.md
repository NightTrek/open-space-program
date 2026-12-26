# Evidence for independent work and complete flight journeys

**M53-01 · Proposed for human review.** This integrates [clock replay](https://github.com/NightTrek/open-space-program/issues/34), [scheduling](https://github.com/NightTrek/open-space-program/issues/41), [separation](https://github.com/NightTrek/open-space-program/issues/42) and [coast comparisons](https://github.com/NightTrek/open-space-program/issues/43). The problem is deciding what can run together while preserving the order of dependent work. None of the example sizes, timings, sample sets or diagnostic cutoffs sets a player limit, review deadline or merge threshold. The test runner and CI retain their existing defaults.

## Finding independent work

Run the [public conversation example](../agent-coordination.md#check-the-conversation-around-each-start) from a trusted checkout. Follow the links before claiming a task. On the first integration trial, the same 16 tasks were eligible with and without comments. Six had conversations worth checking. Only trusted local claims, completion records and the existing PR and path analysis participate in deciding a batch. Anyone can post a notice, edit it later or omit one. A filtered feed can miss it.

```sh
python3 -B tools/test_parallel.py
python3 -B tools/test_parallel.py --measure 20000
python3 -B tools/test_schedule.py
```

One local Python 3.12 trial generated 100,000 tasks in 20,000 groups, 4,000 local claims, 12,000 pull records and 45,000 comments. The planner found 16,000 locally ready tasks, 8,000 independent starts and 8,000 possible successors conditional on the starts finishing. Comment indexing cost about 0.55 s. A separate wide-scope query represented 400 million path matches in summary form. The full command took 9.44 s and peaked at about 157 MiB on this host. These are synthetic data structures in one process. They say little about network traffic, actual team capacity or concurrent database writes. The [ledger experiments](../../verification/claims/README.md) examine the latter under explicit assumptions.

## How long will a flight run take?

Keep phases of a journey on one worker in original order. Compare ordinary submission with longest whole journeys first. Predict the next free worker by accumulated duration, breaking ties by worker number. Keep ordinary submission on an estimated tie or loss. For two workers and journeys lasting 3, 2, 2, 3 and 2 seconds, the original queue finishes in six seconds. Longest first takes seven. The estimator includes this counterexample.

For each journey, rank compatible runs by total duration, breaking ties by the individual phase times. Take the middle observation or the componentwise midpoint of the two central observations. A missing phase cost is estimated from the median per-phase averages of sampled journeys. No compatible history means unknown seconds and a registry-order sketch in phase counts. Sparse data and multiple copies of the same observations can mislead. The tool exposes sample counts and ranges.

```sh
python3 -B tools/schedule.py -j 4 --summary
python3 -B tools/schedule.py -j 4 --summary reports/checks.json
python3 -B tools/schedule.py -j 4 --previous-tests earlier/tests earlier/reports/checks.json
python3 -B tools/schedule.py -j 4 --rendered --previous-tests earlier/tests earlier/reports/rendered.json
```

The last two examples assume a trusted copy of an earlier test registry and its complete reports under `earlier/`. Select the same Godot build and display mode. Only unchanged suite declarations contribute historical estimates. Current compatible samples take priority. Failed runs, interrupted sessions and malformed or incompatible data contribute no estimates. Timing analysis neither opens image paths in reports nor verifies image bytes or producer identity. Review the real code and validate the complete evidence separately.

| Experiment | Registry | Proposed queue | Interpretation |
| --- | ---: | ---: | --- |
| Six small headless journeys, four paired trials | 7.42 s | 5.07 s | Observed median wall time, 703 checks each |
| Four workers, updated headless registry | 430.26 s | 403.43 s | Estimate only |
| Four workers, updated rendered registry | 628.60 s | 591.24 s | Estimate only |

The small trial ran the two orders in both directions. Median summed child CPU time fell from 9.43 to 9.25 seconds, with a CPU increase in one pair. For the larger estimates, [PR 28](https://github.com/NightTrek/open-space-program/pull/28) supplied 242 unchanged journeys. Four pilot journeys and a clock replay lacked samples. Each plan covered 399 distinct phases across 247 journeys. A previous report cannot establish that the current code costs the same. Contention, caches, separate workloads and recording costs can change actual results.

When an original report would produce the suggested order with the runner, `timings_input` names its one-based argument index. A mixed estimate may have no corresponding file, as happened here. A null value offers no timing file to pass through. The ordinary full run remains available regardless of history. Review [the planner](../../tools/schedule.py) and [runner](../../tools/check.py) together before considering any change to live scheduling.

## Evidence that can refute a claim

The [verification catalogue](../../verification/README.md) distinguishes algebraic properties, bounded exploration, independent numerical sampling and full gameplay. The optional proof run checks obligation identities and expected satisfiability per model. The same observations are obtained without a solver. A failing script or missing result cannot stand in for a reproducible dropped part or reversed velocity.

The display replay compares exact state at shared solved ticks under several frame schedules. Delaying cutoff changes the control first, then the tank and impulse. The coast study found an independent near-escape discrepancy on an existing save path. [Issue 54](https://github.com/NightTrek/open-space-program/issues/54) tracks a numerical correction and compatibility with earlier coast anchors. A passing mathematical model alone would have missed it.

## Review and reversal

Review whether advisory conversation links improve coordination, which timing histories are comparable, and whether the model assumptions are useful. A team can ignore the optional inputs, run the standard suite in its existing order and inspect activity in GitHub directly. There is no save migration, required solver, automatic assignment or change to contributor permissions. Any future policy or threshold belongs in the [human decision record](../constraint-review.md) before adoption.

## Reading case records

Godot writes a JSON record on a console line. A valid quoted value can include U+0085, U+2028 or U+2029. In the first [real flight with that title](../../tests/sandbox/centre/titles.gd) Godot passed 22 checks, but the coordinator counted 19 and reported three unterminated strings. The runner now reads the UTF-8 stream with CR, LF or CRLF record boundaries, including partial logs after a timeout. It applies the same boundaries to the case parser, completion markers and separate benchmark. The tests keep a fake marker inside a string and verify the position of a malformed record and a failed case after a real marker. No case count, timeout or evidence requirement changes.

# Spire flight controls · #267

This comparison uses the standalone sandbox on `949f376` and the same base with `2fe3679`. The improved layout is a candidate.

**Separate issue.** This candidate still has the Open Atlas and N interaction tracked in #269. The recording does not exercise that route.

1. Roll out stock Spire while paused. Hold the left mouse button on **Stage**, press **F1**, release over Flight centre, then press **F1** to return. The base activates Stage 0 before release. The candidate keeps the flight unchanged, with Stage 00 ready.
2. Start a fresh Spire rollout and choose **Guide** at 150 km. The time-lapse samples the game solver at matching epochs, including T+55 and T+366.
3. At T+366, press **M** for the map and **M** again to return. On the candidate, press **F3** for detailed controls and **F3** again for the compact view.

The pointer follows scripted input. Both Stage buttons emit a UI signal when F1 hides them. Only the base adds a Stage 0 flight event. On both runs, switching views at T+366 preserves the paused flight. The four PNGs come from the candidate’s native 1280 × 800 viewport. See `timestamps.tsv` for their positions in the comparison.

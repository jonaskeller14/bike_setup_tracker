# Startup benchmark

Times app start against a generated heavy-user dataset (`startup_dataset.dart`):
10 bikes over 5 years, ~10k Strava activities, wear parts replaced on a schedule
(retired and archived generations), forks and shocks serviced and reinstalled
every few months, subcomponents three levels deep, front wheels swapped between
bikes, partial setups, ride feedback with observations and comparisons, test
sessions with their runs, task rules with completion history,
and a few recently trashed rows. Generation is seeded and dated relative to today, so
every run sees the same shape of data.

```bash
flutter test benchmark/startup_benchmark_test.dart
```

The folder is outside `test/`, so CI and a plain `flutter test` skip it.

## What it measures

- **app start**: the repository's construction, `initialize()` and the initial
  streams, in the order `main()` and `LoadingGate` run them, on a file database
  opened like the app's. Each start runs the trash cleanup, which in the app
  runs at most once a day. "gate opens" is when the UI mounts; "settled" is the
  last change notification; "notifications" counts the rebuilds the home page
  would get; "setup resolves" counts the `resolveSetups` runs once setups have
  loaded (the earlier ones have nothing to resolve). A second set of runs adds a
  1 ms periodic timer and reports how long the UI isolate was blocked: "UI
  blocked" sums the gaps between ticks longer than a frame (16 ms), "longest
  stall" is the longest gap. The spinner can't move during a stall. These runs
  are separate because the timer slows the start down.
- **startup queries**: each query alone on a fresh connection, to show which
  one dominates.
- **setup resolution and save**: on a settled app (stats loaded, then no
  notification for 300 ms), one `resolveSetups` over
  the loaded models, then saving one setup: until the repository has
  re-resolved, and how long the UI isolate was blocked until it settled
  (same probe as above). Each run starts from a copy of the seeded database.
- **strava sync**: `setStravaActivities` on a settled app, for one new
  activity and for re-delivering every activity unchanged (what a relaunch
  sync does), plus a full `refreshTaskEntrySnapshots()` (what an import or a
  bike's initial-stats edit runs). Each run starts from a copy of the seeded
  database.

It stops at the data layer. Widget build, plugin start-up and Firebase aren't
included, and it runs on the host VM. Compare runs on the same machine. A phone
is several times slower.

Task-entry snapshots are left empty, so the timings stay comparable with the
rows from before Phase 2, when a full snapshot refresh took hours at this size.
Start only reads the stored column, so the timings don't depend on them.

## Results

Medians in ms. Add a row when you change something on the startup path.

| Date | Commit | Machine | gate opens | stats loaded | settled | notifications | setup resolves | UI blocked | longest stall | Notes |
| ---- | ------ | ------- | ---------: | -----------: | ------: | ------------: | -------------: | ---------: | ------------: | ----- |
| 2026-10-25 | eeccebde | Windows 11, host VM | 3355 | 1367 | 3326 | 24 | – | – | – | Baseline; componentStats query 1191, setups 368, one task snapshot 1114 |
| 2026-10-25 | eeccebde + Phase 1 | Windows 11, host VM | 4613 | 2073 | 4550 | 24 | – | – | – | Startup path unchanged; machine ran ~35% slower than the baseline (componentStats 1665, one task snapshot 1317). Sync: one new activity 2970 (no snapshot refreshed; waits behind the Strava watch queries the write re-runs), unchanged re-delivery of 10k activities 516 (was a full refresh, ≈ 2376 × 1.1 s ≈ 44 min) |
| 2026-10-25 | 0dc90b3f + Phase 2 | Windows 11, host VM | 2877 | 1208 | 2844 | 24 | – | – | – | Startup path unchanged. Snapshots: all timelines 890 (one per-entry query 1089), full refresh incl. writing 2376 snapshots 1271 (was ≈ 2376 × 1.1 s ≈ 44 min). Sync: one new activity 2593, unchanged re-delivery 541 |
| 2026-10-25 | d932279c + Phase 3 | Windows 11, host VM | – | – | – | – | – | – | – | Startup path unchanged, not re-measured (the machine was under load). Sync: unchanged re-delivery 475 (no longer reloads the Strava window or notifies), one new activity 2859, full snapshot refresh 1603 |
| 2026-11-23 | 2f496833 | Windows 11, host VM | 11215 | 4113 | 10998 | 24 | 3 | 8705 | 3376 | Before Phase 4, dataset now with 547 feedbacks and 33 test sessions. The machine ran ~3× slower than in October (the old dataset gave the same numbers, so the slowdown isn't the new rows) |
| 2026-11-23 | 2f496833 + Phase 4 | Windows 11, host VM | 4887 | 4442 | 4693 | 24 | 1 | 4631 | 3520 | Resolve only when setups, bikes, persons or components change; `setups` subscribed before the Strava streams. Same machine state as the row above. The remaining stall is the one resolve (≈ 1.4 s in the app, 0.33 s on the generated models) plus mapping the components and setups rows |
| 2026-11-23 | ec85e41b + Phase 5 | Windows 11, host VM | 1646 | – | – | 24 | 1 | 679 | 494 | `resolveSetups` scans only the adjustable components that are ever on the setup's bike, via their placement intervals. Same session, alternating runs: HEAD 1823 gate, 1361 blocked, 1146 longest stall. One resolve 1431 → 6.2; saving one setup blocks 3200 → 409 (the rest is re-mapping the `setups` join). The machine was idle this time, so compare with the HEAD numbers in this note, not with the rows above |
| 2026-11-24 | 8284af48 + Phase 6 | Windows 11, host VM | 306 | 1891 | 1891 | 24 | 1 | 295 | 153 | Dataset now with forks and shocks serviced every 3–4 months (2380 installations). Stats streams and trash cleanup start after the gate (cleanup at most once a day, unlinked files only after 24 h); setups and components load as three queries each, grouped in Dart; setups resolve only once every required stream has fired; read pool of 2 (WAL). "stats loaded" and "settled" now come after the gate. Idle machine: startup queries setups 36, components 76; saving one setup resolved after 70, blocks 38; one new activity 28. Same loaded session, alternating, HEAD → Phase 6 without / with read pool: gate 5265 → 1484 / 1532, UI blocked 4149 → 2980 / 2888, longest stall 2051 → 877 / 871, setups query 1781 → 216, components 1213 → 443, save one setup resolved 1800 → 280 / 275 and blocked 1786 → 340 / 338, one new activity 5158 → 5250 / 81 |

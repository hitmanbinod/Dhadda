# Phase 1 performance diagnosis (2026-12-12)

Diagnosis only. No app code was changed. Branch `feat/motion-foundation`.
Device: Redmi Note 13 (Adreno 610), HyperOS 2, Android 15, 120 Hz, wireless adb.
All numbers come from `com.dhadda.expense.bench` (profile build, arm64) on Skia
(`dumpsys gfxinfo` showed `Pipeline=Skia (OpenGL)`; saved prefs `renderer=skia`,
`decided=true`). Production and `.dev` were not touched by me.

## Read this first: three measurement traps found on the way

1. **`testWidgets` turns semantics on by default** (`semanticsEnabled = true`).
   `integration_test/scroll_perf_test.dart` inherits that. On this phone
   accessibility is off (`accessibility_enabled=0`), so production runs with no
   semantics tree. With semantics on, the harness paid 1.6 ms per frame (p50)
   in `SEMANTICS`, 20-100 ms when rows were built, and showed 6-7% jank on a
   History fling. With `semanticsEnabled: false` the same fling showed 1-1.8%.
   Every number below is semantics off unless it says otherwise. The existing
   harness should get `semanticsEnabled: false` before it is used as a gate.
2. **Timeline tracing distorts frames.** With the Dart/Embedder/GC streams on and
   the host polling the VM service, every run showed 100 ms stalls about once a
   second and raster times 2-3x worse. Traced runs are used only for relative
   breakdowns (what is inside a frame), never for frame statistics.
3. **A fling in the harness is not a finger.** `tester.fling` on 4 entries a day
   gave 1-2% jank; real `adb input swipe` on the same data gave 3.0% (14 flings).
   Dense days plus events gave 7.8% (12 flings), close to production's 8.0%.
   Real-touch runs are the only ones compared with the 8% baseline.

Tools used (kept in the session scratchpad, not in the repo): a copy of the
scroll harness with ablations, a host collector that polls the VM service
timeline, an in-memory-data app (`hold_app`) driven by real adb swipes, and
`dumpsys SurfaceFlinger --latency`. Data is synthetic and in memory only.

---

## 1. History fling jank

### Method
- Harness (semantics off, Skia, 120 Hz, `flutter run --profile`): History tab in
  the full `RootShell`, "All time", 4 entries a day for 365 days (1,460 rows),
  4 flings down and 4 up (3000 px/s), warm-up flings first. Frame build and
  raster from `FrameTiming`.
- Ablations on the same data: a hand-built list that copies History's row stack
  (`AppCard.group` of `AppListRow` in `Slidable`) with and without parts.
- Real touch: `hold_app` = real `RootShell` with in-memory data, `adb input
  swipe 540 1800 540 600 120` up and down, `SurfaceFlinger --latency` on the
  SurfaceView (BLAST) layer cleared before each swipe, read 0.95 s later,
  jank = presented interval over 12.5 ms (contiguous frames only).

### Raw numbers

Full app, History fling (harness, semantics off). ms.

| Run | fps | gap >12.5 ms | build p50 / p90 / p99 / max | raster p50 / p90 / p99 / max |
|---|---|---|---|---|
| shell, Material icons (a) | 116.2 | 1.8% | 1.59 / 2.13 / 7.60 / 17.8 | 8.19 / 8.68 / 11.17 / 24.4 |
| shell, Material icons (b) | 115.5 | 1.0% | 1.71 / 2.20 / 7.91 / 21.2 | 8.23 / 8.77 / 10.02 / 24.5 |
| shell, emoji category icons | 113.0 | 1.6% | 1.75 / 2.35 / 8.15 / 18.6 | 8.41 / 9.05 / 10.78 / 24.2 |

Ablations on the same list. The "gap" floor of about 2-3% is a harness artefact
(frames not produced at the tail of each fling), so compare deltas, not absolutes.

| Run | build p50 / p99 / max | raster p50 / p90 / p99 |
|---|---|---|
| list only, no bars | 0.48 / 5.94 / 6.95 | 2.14 / 2.37 / 3.54 |
| list + flat capsule, no blur | 0.48 / 5.91 / 6.19 | 2.17 / 2.38 / 3.58 |
| list + the real nav capsule (blur) | 0.50 / 6.06 / 8.59 | 4.11 / 4.30 / 5.37 |
| list + nav blur + top-bar blur (grouped) | 0.50 / 6.35 / 10.3 | 5.62 / 6.29 / 7.82 |
| same, but one list item per row (flat) + nav blur | 0.64 / 2.64 / 3.27 | 4.20 / 4.34 / 5.04 |
| flat + nav blur, no `Slidable` | 0.63 / 2.53 / 2.87 | 4.21 / 4.35 / 5.47 |
| emoji instead of icons, list only | 0.48 / 5.81 / 6.21 | 2.18 / 2.40 / 3.67 |

Real touch (`adb input swipe`, SurfaceFlinger):

| Data | Flings | Mean jank | Median | Frames >25 ms |
|---|---|---|---|---|
| 4 a day, 365 days | 14 | 3.0% | 1.6% | 0 |
| 27 a day + an event every 5th day (9,855 rows, 73 events) | 12 | 7.8% | 3.7% | 13 (25.1 / 33.4 / 50.1 ms) |

(The 7.8% includes one 46% fling; without it 4.6%.) A second d27+events run with
per-frame logging: 1,010 frames over 8.3 ms build or raster; build over 16.7 ms
in 10 frames (max 48.8), raster over 16.7 ms in 51 frames, over 25 ms in 17
(max 123). The slow frames are mostly the raster side.

Inside a frame (traced, relative only): raster p50 8.3 ms = paint (`LayerTree::Paint`)
2.7 + `flushAndSubmit` 2.4 + `SwapBuffers` 2.7 (GPU back-pressure), with about
8 `Canvas::saveLayer` per frame in the shell against 2 in History alone.
A 4-row day section took 4.9 ms to build, a 27-row one 23.9 ms (both inflated by
tracing, ratios are what matter). `Slidable` adds about 0.4 ms per row (1.0 vs
0.64 ms for the row alone, traced). Young-generation GC on the UI thread:
p50 8 ms, max 41 ms, 15 in a 40 s hunt.

### Cause (with evidence)
Two separate things, and the first alone keeps History above target at 120 Hz.

**A. The GPU budget is already spent before any row is drawn.** In the full app
raster p50 is 8.2 ms; the 120 Hz budget is 8.33 ms. The bare list costs 2.1 ms.
The real nav capsule adds 2.0 ms, the grouped top-bar blur another 1.5 ms. The
rest of the shell (pinned filter bar, summary, scrim, `Opacity` layers, about 6
more `saveLayer` per frame) adds about 2.6 ms that I could not split further.
So every frame sits right at the budget and any extra work (new rows, an event
card) misses. Emoji, `MoneyText`/`RichText`, `Slidable` and `InkWell` are not
the cause: emoji changed raster by 0.2 ms and fps by 3; text is 0.02 ms a widget.

**B. New rows build in whole-day lumps.** `_daySection` returns one `Column` with
a header and an `AppCard.group` of every row of that day, as one `SliverList`
item. Entering a day builds all its rows in one frame. Flattening to one list
item per row, with the same nav blur, cut build p99 6.1 to 2.6 ms and max
8.6 to 3.3 ms in the harness. At 4 rows a day the lump is about 2-5 ms; at 27 it
is about 24 ms (traced), well past 8.33 ms, and an event card is a heavier lump.
That matches "a missed frame each time new rows build" and the real-touch runs:
dense plus events gave 7.8% against 3.0% for sparse days. I did not isolate
events from density (they were combined); that is open.

### Proposed fix
1. **Per-row sliver items** (header item, then one item per row, rounded first/last,
   hairline dividers drawn by the row) so a frame builds one row. Measured build
   p99 -57%, max -62%, gap 2.3% to 0.1%. Risk: medium. It touches History
   structure, the symmetry and consistency rules, and tests that look for the
   day total and card structure. Event cards stay one item per event card.
2. **Cut the per-frame blur cost while scrolling.** Options for the owner: swap the
   nav and top-bar `BackdropFilter` for a flat translucent fill during scroll
   and restore it at rest; or lower sigma/area. Expected raster p50 8.2 to about
   4.7 ms (nav 2.0 plus top 1.5 measured). Risk: visual, it changes the glass
   look in motion, so it needs the owner's decision.
3. **Stop rebuilding every tab on a tab hop** (see item 3) and memoize History's
   filtered list and day groups, which `build` recomputes on every rebuild.
4. Make `scroll_perf_test` semantics-off and add a dense-plus-events seed so the
   gate resembles production.

Expected: 1+2 together should take real-touch jank on dense data from about 8%
to a few percent. Confidence: A and B as causes are high (measured A/B on the
device); the size of the gain on production data is medium, because I could not
see production data and could not separate events from density.

---

## 2. Cold start

### Method
- `flutter run --profile --trace-startup` (writes `build/start_up_info.json`),
  then the VM service timeline and the Dart CPU samples of that same process
  (the timeline buffer still held the startup events; samples are 1 ms).
- `am start -W` after `force-stop`, 5 runs, plus logcat timestamps.
- Profile build only: no release `.bench` exists. Release is faster (no VM
  service, no timeline), so read the shape, not the absolute values.

### Raw numbers (profile, Skia, ms)

`--trace-startup`, run 1 (run 2, a fresh install, in brackets):
engine enter to framework init 393.6 (485.7); framework init to first frame
built 91.2 (39.3); first frame **built** 484.7 (525.0); first frame
**rasterized** 860.7 (902.4). Flutter's "Time to first frame" is the built
time; the first frame the user can see is the rasterized one.

Timeline from the engine's first event:

| Span | ms | What |
|---|---|---|
| 0 to 134 | 134 | engine setup, font manager at 134 |
| 134 to 393 | 259 | Dart VM start, snapshot load, `main()` to binding init (native, not app code) |
| 396 to 484 | 87 | first `BUILD` (see below) |
| 491 to 632 | 141 | first `BeginFrame`: 120 ms of layout |
| 632 to 751 | 119 | waiting for the raster side; the DB opens on another isolate |
| 751 to 841 | 90 | first raster: about 40 ms of GL shader compile (`cache_miss`), 74 ms in `flushAndSubmit` |

CPU samples inside the first build (64 samples): `RootShell.initState` 43, of
which `Reminders.refresh` to `initializeTimeZones()` 42 (a full tz database
deserialize and a 21-sample `Uint8List.fromList` copy); `AppTheme.build` 13
(`ColorScheme.fromSeed`, light and dark). The first frame builds and lays out
all four tabs (`_LentScreenState.build`, `_HistoryScreenState.build` and the
others appear): the shell uses an `IndexedStack`.

`am start -W` TotalTime, ms:

| State | Runs | Median |
|---|---|---|
| `.bench` as installed (`dexopt status=run-from-apk`) | 1748, 1426, 1470, 1479, 1687 | 1479 |
| after `cmd package compile -m speed -f` on `.bench` | 1157, 1110, 1089, 1077, 1057 | 1089 |

Production's dexopt state is `speed-profile (reason=baseline)`. `.bench` and
`.dev` are `run-from-apk`.

Logcat milestones for one compiled run, from `START`: process 27, app class
loader 182, libflutter loaded 463, engine/VM starts 502, SurfaceView 846,
first draw 1053, `Displayed` 1088.

### Cause (with evidence)
Roughly: 0.5 s of system, Java and engine start (not Dart), 0.26 s of VM start
before `main`, then app work of about 90 ms build + 140 ms first frame + a
cold raster. Within the app's own control:

1. `initializeTimeZones()` runs synchronously in `RootShell.initState` through
   `Reminders.refresh`, on every launch, even with no reminders: **about 43 ms**
   of the 87 ms first build.
2. The first frame builds all four tabs: about **140 ms** frame, most of it
   layout of tabs that are not visible.
3. Dark and light `ColorScheme.fromSeed` both built eagerly: about 13 ms.
4. First launch after install: a cold GL program cache costs about 40 ms of
   shader compile in the first raster, and the Java side runs `run-from-apk`
   until Android dexopts it (about 400 ms slower: 1479 vs 1089). This explains
   "1,439 ms on the first run" against "770 ms" later, which fits production's
   `speed-profile` state after the background job.
5. Unquantified: `RendererPolicy.applyTo` runs a synchronous
   `SharedPreferences.commit()` on the main thread before `super.onCreate` on
   every launch while the saved renderer is `skia`. I could not time it without
   changing code. The 21 plugins registered in `configureFlutterEngine` are also
   on this path (not measured).

### Proposed fix
- Defer time zone init until a loan reminder is actually scheduled, or after the
  first frame. Gain about 40 ms (profile), probably 25-30 ms release. Risk: low.
- Build non-visible tabs after the first frame, one per frame, keeping them built
  afterwards (the roadmap wants tabs to stay built). Gain: first frame down by
  perhaps 60-90 ms. Risk: low-medium; first hop before warm-up must not hitch.
- Build only the active theme eagerly. Gain about 6 ms. Risk: low.
- First-install cost: give the owner `adb shell cmd package compile -m speed-profile
  -f com.dhadda.expense` as part of the install command, or ship a baseline
  profile with the app's own classes. Gain on a fresh install: up to about 400 ms.
  Risk: none for the compile command; a profile adds build work.
- Skia shader warm-up bundle (`--bundle-sksl-path`) for first-run raster. Gain
  about 40 ms, first run only. Risk: build step, may be dropped by Flutter.
- Move the `RendererPolicy` commit off the main thread (`apply()` after launch).
  Gain: unknown, probably 10-30 ms. Risk: low, but a crash between the write
  and the launch weakens the safety net.

Honest expectation: 770 to about 520-620 ms from the app-side items. **Under 500 ms
probably needs a different definition of "first frame"** (a native launch window
or a trivially cheap first Flutter frame), because about 0.75 s of the profile
time is process, Java, engine and VM start. Confidence in the causes: high for 1
and 2 (CPU samples and timeline); low for the absolute release gain.

---

## 3. Rare stalls of 42-67 ms

### Method
A scripted first-visit hunt (harness, semantics off, 4 rows a day, shell, Skia),
frames timed per step, with the VM `GC` stream only (light) joined to frames by
timestamp. Plus the real-touch frame log from item 1.

### Raw numbers
Worst frames per step (ms):

| Step | Build | Raster |
|---|---|---|
| mount Home | 70.9 | 19.1 |
| first History tab | 44.6 | 18.1 |
| History, pick "All time" | 46.9, 31.0 | 43.2 |
| first History fling | 43.9, 37.3, 18.2, 14.4 | about 25 frames at 16-30 |
| History fling back up | 15.5 | 30.8, 33.7, 25.0 |
| first Insights / Ledger tab | 26.5 / 22.9 | 13.6 / 10.7 |
| Home / History / Insights / Ledger **again** | 24.6 / 24.5 / 23.9 / 22.9 | 5-15 |
| open entry details | 30.3, 20.7 | 17.2 |
| open Add (1st / 2nd) | 22.4 / 16.7 | 17.1 / 8.6 |

GC on the UI thread: young-generation p50 8.1 ms, max 41.3 (n=15); old-generation
max 15.7 ms (n=5). Only 7 of the 46 slow frames overlapped a GC event.
Real touch (dense plus events): raster over 25 ms in 17 frames, build over 25 ms
in 4 (35.9 to 48.8).

### Cause (with evidence)
Three kinds, none of them shader compile in steady state:
1. **UI thread, first use of a screen or state:** 40-70 ms builds (mount, first
   History tab, the All-time re-filter, the first long fling). Matches the 42-67 ms
   figure best. They fall in builds, not raster.
2. **UI thread, every tab hop:** a constant 23-25 ms build, first visit or not. It is
   one frame per hop and costs 2-3 missed frames at 120 Hz. Likely cause: the
   shell's `setState` rebuilds the whole `pages` list, and
   `HistoryScreen.build` recomputes `_filtered` and `_dayGroups` over every row
   each time; **not proven** (no per-widget trace of a hop).
3. **Raster thread, at the start of a fling after idle:** runs of 16-34 ms frames
   at the first fling and the first fling back, 40-50 ms at the extremes.
   Consistent with GPU clock ramp-up on Adreno plus the blur load, but I could
   not read the GPU clock (`kgsl` is permission-denied), so this is
   **inferred, not confirmed**.
GC contributes occasionally (up to 41 ms) but is not the main source.
Shader compile appeared only at the very first use after install (a few ms
each, `shader_compile` events), not during later flings.

### Proposed fix
- Warm the History list and the other tabs after the first frame (item 2 change).
- Stop rebuilding hidden tabs on a hop; keep the filtered list and day groups in
  a memo keyed on the store revision and the filter. Gain: up to 23 ms per hop.
  Risk: low-medium (cache invalidation).
- For the raster ramp: cheaper blur at fling start (item 1, fix 2).
Confidence: medium. Item 1 above is the cause I would act on first.

---

## 4. Renderer policy

### How the decision is made today (read from the code)
`RendererPolicy.kt` (native) and `lib/renderer_policy.dart`:
1. Every install starts on Impeller (Flutter default). Prefs `dhadda_renderer`:
   `renderer`, `decided`, `impeller_raster_ms`, `skia_unconfirmed`.
2. Each launch, Dart `start()` asks native for `state`. If `decided` it stops.
   If the launch was forced by a benchmark flag it also stops.
3. Otherwise it skips the first 60 frames of the process, collects the raster
   time of the next 240, takes their **p75**, and decides once:
   - active Impeller: p75 over **12.0 ms** saves `skia` (`decided=false`, keeps the
     p75); otherwise saves `impeller`, **`decided=true`, forever**.
   - active Skia (next launch): keeps Skia only if its p75 is at most 0.8 of the
     stored Impeller p75; either way **`decided=true`, forever**.
4. The 300-frame counter starts at zero every launch and is not saved. Nothing
   re-opens a decided choice (no app or OS update, no growth of data).
5. Safety: two Skia launches in a row that never reach Dart flip back to
   Impeller for good. Each Skia launch does a synchronous prefs `commit()` first.

### Flaws
- **One shot, permanent, from the first session.** The sample is whatever the
  first 300 delivered frames were. A frame only exists when something animates, so
  a near-empty first session may never reach 300 frames, or reach them mostly
  on short, light animations.
- **The 300 frames can never accumulate across sessions.** On this phone an empty
  app produced 455 frames in 24 tab hops (about 19 a hop), so a new user needs
  about 16 hops in one sitting; a shorter session leaves the app undecided on
  Impeller indefinitely.
- **The threshold sits on a fragile value.** The saved bench record has
  `impeller_raster_ms=11.796`, just under 12.0, yet `renderer=skia`. The current
  `decide()` cannot produce that (a p75 under 12.0 saves Impeller). It likely
  comes from an older threshold or a manual edit, but it shows the phone's real
  p75 can sit on either side of 12.0 between sessions (18.55 was logged on
  2026-12-10).
- 12.0 ms is an absolute number, not tied to the refresh rate (8.33 ms at 120 Hz,
  16.7 ms at 60 Hz).
- On Vulkan, raster time includes waiting for a swapchain image, so it is a noisy
  proxy for GPU cost: it reads high even on a light screen.
- The Skia opt-out the native side relies on is deprecated: the engine logs
  "Impeller opt-out deprecated ... going to go away in an upcoming Flutter
  release". When it goes, the whole mechanism silently does nothing.

### What I measured
The task's premise (a near-empty first session locks onto Impeller) was **not
reproduced on this phone**. On Impeller, the policy's window (frames 61-300)
gave: empty app, tab hops, p75 **18.62 ms**; 30 entries, hops and History
flings, **19.22 ms**; 1,460 entries, History flings, **20.18 ms**. All three are
over 12.0, so all three would have chosen Skia. On Adreno 610, Impeller is slow
regardless of content (p50 17.7-19.7 ms). The flaw is real in structure and for
other GPUs, but this phone would not have shown it.

### Proposed rule
1. **Decide from scroll work, not startup frames.** Count only frames while a
   `Scrollable` is moving or a route animates, and accumulate them across launches
   in prefs (a running histogram or a rolling median), needing, say, 600 such
   frames and at least 3 separate gestures before any decision.
2. **Compare to the refresh budget:** Impeller is "too slow" when p75 raster is
   over about 0.8 x the frame period of the measured refresh rate, with a margin
   band (for example 9-12 ms at 120 Hz) that means "keep measuring", not a
   decision.
3. **Device-class default as a starting point:** a short list of SoC models
   (`Build.SOC_MODEL`, API 31+) known to be slow on Impeller (Adreno 6xx below
   650, Mali-G5x/G6x) starts on Skia; everything else starts on Impeller. The
   measurement can still overturn it either way. This removes the first-session
   Impeller phase on known-slow parts. Risk: the list needs upkeep.
4. **Make `decided` expire:** store `appVersionCode`, `Build.VERSION.SDK_INT` and
   the measured refresh rate with the decision, and re-open it when any changes.
5. Keep the crash-safe fallback, and keep it independent of the new logic.
6. Plan for the opt-out going away: decide now whether Skia is worth carrying,
   or fix the blur cost (item 1) so Impeller is acceptable.

### Migration of existing installs
Add `policy_v` to the prefs.
- `policy_v` missing and `renderer=skia, decided=true` (this phone, production):
  keep Skia, set `policy_v=2`, and let it be re-checked only by rule 4.
- `renderer=impeller, decided=true`, from the old rule: set `decided=false`, keep
  Impeller for that launch, run the new scroll-based measurement; this is the only
  group the old rule could have locked in wrongly.
- `decided=false` (still measuring): reset the counters and continue under the new
  rule.
Native code keeps reading old keys, so a downgrade does not corrupt anything.

Confidence: high on how the decision works and on its structural gaps; low on how
often it mis-decides in the field, since this phone behaved correctly.

---

## What I could not determine
- Production's real data mix. I could not read it. Density and events were
  tested only as one combined case (27 a day plus events); their separate shares
  of the 8% are unknown.
- A release-build cold start. `.bench` is a profile build; absolute numbers for
  the 770 ms and 1,439 ms figures are not reproduced, only their shape. The
  Java-side cost of `RendererPolicy.applyTo`, plugin registration and
  `Application.onCreate` was not isolated.
- The cause of the 23-25 ms tab-hop frame (hypothesis only) and of the raster
  runs at fling start (GPU clock ramp is inferred; the clock is unreadable).
- How the remaining 2.6 ms of raster in the shell, beyond the two blurs, splits
  between the pinned header, scrim and `saveLayer`s.
- Whether the 100 ms stalls seen in traced runs happen at all without tracing.
  Clean runs showed 25-45 ms at most.
- Impeller on a second GPU class. Only Adreno 610 was available.

## Process notes
- One phone stop. At 19:30 the screen timed out during a long harness run (synthetic
  input does not keep it awake), wireless adb dropped, and `isKeyguardShowing=true`
  with the device dozing. I ran no input and no test until 19:40, when the device
  was awake, unlocked, with `.bench` on top. After that my measurement apps held
  a keep-screen-on flag (`WakelockPlus`, an app flag, not a system setting).
- Input sent to `.bench`: taps on the History tab, the date pill and "All time"
  (three sessions, nine taps) and 38 swipes; each was preceded by the call,
  keyguard, rotation and top-activity check.
- Non-input actions on `.bench` only: `adb connect` after the link dropped;
  `cmd package compile -m speed-profile` and `-m speed` (package dexopt, not a
  system setting) to test the `run-from-apk` effect. `.bench` now holds the real
  app (HEAD, profile) and Skia state unchanged.
- `.dev` shows `lastUpdateTime 2026-12-12 18:41:20`, before this session's first
  command; I did not install `.dev`. Production `com.dhadda.expense`
  `lastUpdateTime` is still **2026-12-11 13:10:44**.
- No processes left running; `.bench` force-stopped.

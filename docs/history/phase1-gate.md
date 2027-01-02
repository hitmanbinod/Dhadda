# Phase 1 frame gate (2026-12-12)

App code at `78967f3`. Redmi Note 13, 120 Hz, Skia, `com.dhadda.expense.bench`
(profile, arm64), USB and charging. "Late" is a presented interval over 12.5 ms
(`dumpsys SurfaceFlinger --latency`). "Before" is `phase1-diagnosis.md` for
History and cold start, and the earlier motion-foundation run for pages and tabs.
Those runs used wireless adb on battery, so small differences are not meaningful.

## Frames

| Scenario | Before | Now | Target | Result |
|---|---|---|---|---|
| History fling, 27 entries a day plus events (14 flings) | 7.8% | 0.2% (4 of 1,750) | < 3% | pass |
| History fling, 4 entries a day (14 flings) | 3.0% | 1.8% (32 of 1,730) | < 3% | pass |
| Page push, Settings to Edit Home (8) | 3.0% | 1.2% | <= 2% | pass |
| Page pop (8) | 3.5% | 1.1% | <= 2% | pass |
| Tab hop, all directions (56) | 1.5% | 1.5% (29 of 1,986) | <= 2% | pass |

- p90 interval is 8.4 ms (one 120 Hz period) for pages and tabs.
- The sparse History total comes mostly from two flings (7.4% and 17.6%); the
  median fling had no late frame. The longest gap was 25.1 ms.
- In the first tab set, two of eight hops back to Home dropped 5 and 7 frames. A
  second set of 12 dropped none or one each. Both sets are counted above.
- History used the real shell with in-memory data (same test app as the
  diagnosis); pages, tabs and cold start used the real app, which holds no entries.

## Cold start (`am start -W` TotalTime, 6 runs each)

| State | Before (median) | Now (median) |
|---|---|---|
| As installed (`run-from-apk`) | 1,479 ms | 1,713 ms (1,470 to 2,004) |
| After `cmd package compile -m speed -f` | 1,089 ms | 1,025 ms (969 to 1,087) |

Not proven. The compiled state is about 60 ms faster; the as-installed state was
slower and very spread out right after install. Profile builds also start slower
than release, so the 550 to 600 ms target can only be checked on a release build.

## Renderer policy v2 on the device

First launch kept `skia` + `decided` and recorded `policy_v=2`, `sdk=35`.

Trap for later runs: the in-memory test app never calls `RendererPolicy.start`, so
two launches of it leave `skia_unconfirmed=2` and the next real launch would fall
back to Impeller. Reset that key in `.bench` before measuring the real app.

## Re-check after the decimals batch (2026-12-13)

Code at `79dc88f` (decimals, calculator, money bar glide, solid top bar and
pinned strip, pressed rows). Same method: `.bench` profile build of the
in-memory app (`d27ev`, 9,855 entries, 73 events), Skia, wireless adb,
History All time, 8 down and 8 up flings.

| Scenario | Before (`78967f3`) | Now |
|---|---|---|
| History dense fling | 0.23% (4 of 1,764 frames) | 0.45% (9 of 2,016) |

No frame over 25 ms. The difference is a few single late frames, within noise,
and far under the 3% target. The solid bars do not change scrolling: the blur
already went flat while a list moved. The money bar glide was seen on the phone:
History's Net (−रू 515,043.50) glided once to its end and back; Home's totals fit
and stayed still.

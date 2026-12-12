import 'dart:developer' show Timeline;
import 'dart:ui' show FramePhase, FrameTiming, PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';

/// Per-device renderer choice (Android `RendererPolicy`), policy version 2.
///
/// Every device starts on Impeller, Flutter's default. The app times the GPU
/// (raster) thread only for frames that matter: while a vertical list is
/// moving or a route is animating. Those times pile up across launches in a
/// small histogram (see [bucketMs]) with a count of separate gestures. Once
/// there are [minFrames] frames from at least [minGestures] gestures, the
/// typical (p75) frame is compared with the display's frame period, not a
/// fixed number of milliseconds:
///
/// - Impeller over [slowFactor] x period: Skia from the next launch.
/// - Impeller under [fineFactor] x period: Impeller for good.
/// - In between: keep measuring up to [capFrames], then split the band in two.
///
/// After one measured stretch on Skia it is kept only when its p75 is at most
/// [skiaMustBeAtMost] x Impeller's, measured the same way. A decision is
/// re-opened only when the Android SDK level changes (not on app updates).
///
/// Nothing changes during a session: the renderer is fixed when the engine
/// starts. If Skia fails to start (two launches in a row never reach Dart),
/// the native side goes back to Impeller by itself, independent of all this.
class RendererPolicy {
  RendererPolicy._();

  static const MethodChannel _channel = MethodChannel('expense/renderer');

  /// Prefs layout version written by this code.
  static const int policyVersion = 2;

  /// Meaningful frames and separate gestures needed before any decision.
  static const int minFrames = 600;
  static const int minGestures = 3;

  /// Frames after which a result still inside the margin band is settled.
  static const int capFrames = 2000;

  /// Impeller is "too slow" over this many frame periods ...
  static const double slowFactor = 1.2;

  /// ... and "fine" under this many. Between the two, keep measuring.
  static const double fineFactor = 1.0;

  /// At the cap, a p75 over this many periods (the middle of the band) still
  /// counts as slow, like the old single threshold did.
  static const double tieFactor = 1.1;

  /// Skia is kept only when clearly faster than Impeller was.
  static const double skiaMustBeAtMost = 0.8;

  /// Raster histogram: [bucketCount] buckets of [bucketMs]; the last one also
  /// holds everything slower.
  static const double bucketMs = 0.5;
  static const int bucketCount = 100;

  /// A gesture starts only if the previous activity ended at least this long
  /// ago, so a chain of flings is one gesture.
  static const Duration gestureGap = Duration(milliseconds: 500);

  // --- decision (pure) ---------------------------------------------------

  /// What to save, or null to keep measuring.
  @visibleForTesting
  static ({String renderer, bool decided, double? impellerRasterMs})? decide({
    required String active,
    required double p75RasterMs,
    required double impellerRasterMs,
    required int frames,
    required int gestures,
    required double refreshRate,
  }) {
    if (frames < minFrames || gestures < minGestures) return null;
    if (active == 'impeller') {
      final period = framePeriodMs(refreshRate);
      bool slow;
      if (p75RasterMs > period * slowFactor) {
        slow = true;
      } else if (p75RasterMs < period * fineFactor) {
        slow = false;
      } else if (frames < capFrames) {
        return null;
      } else {
        slow = p75RasterMs > period * tieFactor;
      }
      return slow
          ? (renderer: 'skia', decided: false, impellerRasterMs: p75RasterMs)
          : (
              renderer: 'impeller',
              decided: true,
              impellerRasterMs: p75RasterMs,
            );
    }
    if (active == 'skia') {
      final keep =
          impellerRasterMs > 0 &&
          p75RasterMs <= impellerRasterMs * skiaMustBeAtMost;
      return (
        renderer: keep ? 'skia' : 'impeller',
        decided: true,
        impellerRasterMs: null,
      );
    }
    return null;
  }

  /// Frame period in milliseconds; 60 Hz when the rate is unknown.
  @visibleForTesting
  static double framePeriodMs(double refreshRate) =>
      1000.0 / (refreshRate >= 24 && refreshRate <= 500 ? refreshRate : 60.0);

  // --- migration (pure) --------------------------------------------------

  /// Changes to save before measuring, or null for none.
  ///
  /// - No policy_v, Skia decided: keep it (the owner's phone, production) and
  ///   remember the SDK.
  /// - No policy_v, Impeller decided: undecided again, measure the new way.
  /// - No policy_v, undecided: restart the counters under the new rule.
  /// - policy_v 2, decided, SDK changed (and not a benchmark build): start
  ///   over on Impeller. A decision with no SDK recorded just records it.
  @visibleForTesting
  static ({
    String renderer,
    bool decided,
    double? impellerRasterMs,
    int? sdk,
    bool resetProgress,
  })?
  planMigration({
    required int policyV,
    required String renderer,
    required bool decided,
    required int storedSdk,
    required int currentSdk,
    required bool bench,
  }) {
    if (policyV < policyVersion) {
      if (decided && renderer == 'skia') {
        return (
          renderer: 'skia',
          decided: true,
          impellerRasterMs: null,
          sdk: currentSdk,
          resetProgress: false,
        );
      }
      return (
        renderer: renderer,
        decided: false,
        impellerRasterMs: null,
        sdk: null,
        resetProgress: true,
      );
    }
    if (!decided || bench || currentSdk <= 0) return null;
    if (storedSdk == currentSdk) return null;
    if (storedSdk <= 0) {
      return (
        renderer: renderer,
        decided: true,
        impellerRasterMs: null,
        sdk: currentSdk,
        resetProgress: false,
      );
    }
    return (
      renderer: 'impeller',
      decided: false,
      impellerRasterMs: 0,
      sdk: null,
      resetProgress: true,
    );
  }

  // --- histogram (pure) --------------------------------------------------

  @visibleForTesting
  static List<int> parseHistogram(String? text) {
    final out = List<int>.filled(bucketCount, 0);
    if (text == null || text.isEmpty) return out;
    final parts = text.split(',');
    for (var i = 0; i < parts.length && i < bucketCount; i++) {
      out[i] = int.tryParse(parts[i]) ?? 0;
    }
    return out;
  }

  @visibleForTesting
  static String encodeHistogram(List<int> hist) => hist.join(',');

  @visibleForTesting
  static void addToHistogram(List<int> hist, double ms) {
    final i = (ms / bucketMs).floor().clamp(0, bucketCount - 1);
    hist[i]++;
  }

  @visibleForTesting
  static int frameCount(List<int> hist) => hist.fold(0, (a, b) => a + b);

  /// p75 in milliseconds, interpolated inside its bucket.
  @visibleForTesting
  static double p75Ms(List<int> hist) {
    final total = frameCount(hist);
    if (total == 0) return 0;
    final target = total * 0.75;
    var seen = 0;
    for (var i = 0; i < hist.length; i++) {
      if (hist[i] == 0) continue;
      if (seen + hist[i] >= target) {
        return (i + (target - seen) / hist[i]) * bucketMs;
      }
      seen += hist[i];
    }
    return hist.length * bucketMs;
  }

  /// Whether a frame that began at [startMicros] falls inside any [spans] of
  /// activity (a little slack each side for the frame around the edge).
  @visibleForTesting
  static bool inSpans(int startMicros, List<(int, int)> spans) {
    const slack = 20000;
    for (final (from, to) in spans) {
      if (startMicros >= from - slack && startMicros <= to + slack) return true;
    }
    return false;
  }

  // --- what counts as a meaningful frame --------------------------------

  static bool _collecting = false;
  static final Set<Object> _scrolling = <Object>{};
  static final Object _unknownScrollable = Object();
  static int _transitions = 0;
  static int _spanStart = -1;
  static const int _farPast = -9007199254740991;
  static const int _farFuture = 9007199254740991;
  static int _lastEnd = _farPast;
  static int _newGestures = 0;
  static final List<(int, int)> _spans = [];
  static bool _activeSinceBatch = false;

  static bool get _active => _scrolling.isNotEmpty || _transitions > 0;

  static void _touch() {
    if (!_collecting) return;
    final now = Timeline.now;
    if (_active) {
      if (_spanStart < 0) {
        _spanStart = now;
        _activeSinceBatch = true;
        if (now - _lastEnd >= gestureGap.inMicroseconds) _newGestures++;
      }
    } else if (_spanStart >= 0) {
      _spans.add((_spanStart, now));
      if (_spans.length > 64) _spans.removeRange(0, _spans.length - 64);
      _spanStart = -1;
      _lastEnd = now;
    }
  }

  /// Root scroll listener (MaterialApp builder). Vertical scrollables only,
  /// like the glass bars: a chip row is not the load we are measuring.
  static bool onScroll(ScrollNotification n) {
    if (!_collecting || n.metrics.axis == Axis.horizontal) return false;
    final id = n.context ?? _unknownScrollable;
    if (n is ScrollStartNotification) {
      _scrolling.add(id);
    } else if (n is ScrollEndNotification) {
      _scrolling.remove(id);
    } else {
      return false;
    }
    _scrolling.removeWhere((c) => c is BuildContext && !c.mounted);
    _touch();
    return false;
  }

  /// Navigator observer: a route animating (push, pop, sheet, dialog) counts.
  static final NavigatorObserver routeObserver = _RouteObserver();

  // --- measuring ---------------------------------------------------------

  static bool _started = false;
  static String _active0 = 'impeller';
  static double _impellerMs = 0;
  static List<int> _hist = List<int>.filled(bucketCount, 0);
  static int _gestures = 0;
  static int _unsaved = 0;
  static bool _clockChecked = false;
  static bool _clockOk = true;
  static int _sdk = 0;

  static double get _refreshRate {
    final views = PlatformDispatcher.instance.views;
    return views.isEmpty ? 60.0 : views.first.display.refreshRate;
  }

  /// Starts measuring if this device has no final choice yet. Android only.
  static Future<void> start() async {
    if (_started || kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    _started = true;
    final Map<String, Object?>? state;
    try {
      state = await _channel.invokeMapMethod<String, Object?>('state');
    } catch (_) {
      return;
    }
    if (state == null) return;
    final active = state['active'] as String? ?? 'impeller';
    // A launch forced by a benchmark flag differs from the saved choice.
    var renderer = state['saved'] as String? ?? 'impeller';
    if (active != renderer) return;
    var decided = state['decided'] == true;
    var hist = parseHistogram(state['hist'] as String?);
    var gestures = (state['gestures'] as num? ?? 0).toInt();
    var impellerMs = (state['impellerRasterMs'] as num? ?? 0).toDouble();
    final currentSdk = (state['currentSdk'] as num? ?? 0).toInt();

    final plan = planMigration(
      policyV: (state['policyV'] as num? ?? 0).toInt(),
      renderer: renderer,
      decided: decided,
      storedSdk: (state['sdk'] as num? ?? -1).toInt(),
      currentSdk: currentSdk,
      bench: state['bench'] == true,
    );
    if (plan != null) {
      renderer = plan.renderer;
      decided = plan.decided;
      if (plan.resetProgress) {
        hist = List<int>.filled(bucketCount, 0);
        gestures = 0;
      }
      if (plan.impellerRasterMs != null) impellerMs = plan.impellerRasterMs!;
      await _save(
        renderer: renderer,
        decided: decided,
        impellerRasterMs: plan.impellerRasterMs,
        sdk: plan.sdk,
        hist: plan.resetProgress ? '' : null,
        gestures: plan.resetProgress ? 0 : null,
        policyV: policyVersion,
      );
    }
    // The saved choice changed: this launch keeps what it started with.
    if (decided || renderer != active) return;

    _sdk = currentSdk;
    _active0 = active;
    _impellerMs = impellerMs;
    _hist = hist;
    _gestures = gestures;
    _collecting = true;
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
    WidgetsBinding.instance.addObserver(_Lifecycle());
  }

  static void _onTimings(List<FrameTiming> timings) {
    if (!_collecting || timings.isEmpty) return;
    if (!_clockChecked) {
      // Frame timestamps share the timeline clock; if they ever did not, fall
      // back to "anything was active since the last batch".
      _clockChecked = true;
      final age =
          Timeline.now - timings.last.timestampInMicroseconds(FramePhase.rasterFinish);
      _clockOk = age >= -50000 && age < 30 * 1000000;
    }
    final stillActive = _active;
    final spans = [..._spans, if (_spanStart >= 0) (_spanStart, _farFuture)];
    for (final t in timings) {
      final counts = _clockOk
          ? inSpans(t.timestampInMicroseconds(FramePhase.vsyncStart), spans)
          : _activeSinceBatch;
      if (!counts) continue;
      addToHistogram(_hist, t.rasterDuration.inMicroseconds / 1000.0);
      _unsaved++;
    }
    _activeSinceBatch = stillActive;
    _gestures += _newGestures;
    _unsaved += _newGestures;
    _newGestures = 0;
    _maybeDecide();
    if (_collecting && _unsaved >= 200) flush();
  }

  static void _maybeDecide() {
    final result = decide(
      active: _active0,
      p75RasterMs: p75Ms(_hist),
      impellerRasterMs: _impellerMs,
      frames: frameCount(_hist),
      gestures: _gestures,
      refreshRate: _refreshRate,
    );
    if (result == null) return;
    _collecting = false;
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    _save(
      renderer: result.renderer,
      decided: result.decided,
      impellerRasterMs: result.impellerRasterMs,
      sdk: result.decided && _sdk > 0 ? _sdk : null,
      hist: '',
      gestures: 0,
      policyV: policyVersion,
    );
  }

  /// Writes the running totals so they survive the process.
  @visibleForTesting
  static void flush() {
    if (!_collecting) return;
    _unsaved = 0;
    _channel
        .invokeMethod<void>('progress', {
          'hist': encodeHistogram(_hist),
          'gestures': _gestures,
        })
        .catchError((Object _) {});
  }

  static Future<void> _save({
    required String renderer,
    required bool decided,
    double? impellerRasterMs,
    int? sdk,
    String? hist,
    int? gestures,
    required int policyV,
  }) async {
    try {
      await _channel.invokeMethod<void>('save', {
        'renderer': renderer,
        'decided': decided,
        'impellerRasterMs': ?impellerRasterMs,
        'sdk': ?sdk,
        'hist': ?hist,
        'gestures': ?gestures,
        'policyV': policyV,
      });
    } catch (_) {}
  }
}

class _Lifecycle with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) RendererPolicy.flush();
  }
}

class _RouteObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is! TransitionRoute) return;
    final animation = route.animation;
    if (animation == null) return;
    var running = false;
    animation.addStatusListener((status) {
      final now = status == AnimationStatus.forward ||
          status == AnimationStatus.reverse;
      if (now == running) return;
      running = now;
      RendererPolicy._transitions += now ? 1 : -1;
      RendererPolicy._touch();
    });
    if (animation.status == AnimationStatus.forward) {
      running = true;
      RendererPolicy._transitions++;
      RendererPolicy._touch();
    }
  }
}

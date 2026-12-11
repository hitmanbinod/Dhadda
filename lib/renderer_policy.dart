import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

/// Per-device renderer choice (Android `RendererPolicy`).
///
/// Every device starts on Impeller, Flutter's default. While the user uses
/// the app, this times real frames on the GPU (raster) thread. A GPU that
/// cannot draw the app's blur in time (typical of budget Adreno/Mali parts)
/// gets Skia from the next launch; after one measured session on Skia the
/// faster of the two is kept for good. Strong GPUs stay on Impeller.
///
/// Nothing changes during a session: the renderer is fixed when the engine
/// starts. If Skia fails to start (two launches in a row never reach Dart),
/// the native side goes back to Impeller by itself.
class RendererPolicy {
  RendererPolicy._();

  static const MethodChannel _channel = MethodChannel('expense/renderer');

  /// Startup frames (shader warm-up, first layout) are not typical.
  static const int skipFrames = 60;

  /// Frames measured before deciding.
  static const int sampleFrames = 240;

  /// Impeller is "too slow" when the typical (p75) frame needs more GPU time
  /// than this: it cannot hold 60 fps with headroom, let alone 90/120.
  static const double slowRasterMs = 12.0;

  /// Skia is kept only when clearly faster than Impeller was.
  static const double skiaMustBeAtMost = 0.8;

  static bool _started = false;

  /// What to save after a measured session, or null to keep measuring.
  @visibleForTesting
  static ({String renderer, bool decided, double? impellerRasterMs})? decide({
    required String active,
    required double p75RasterMs,
    required double impellerRasterMs,
  }) {
    if (active == 'impeller') {
      return p75RasterMs > slowRasterMs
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

  /// p75 of raster durations in milliseconds.
  @visibleForTesting
  static double p75Ms(List<int> rasterMicros) {
    final sorted = [...rasterMicros]..sort();
    return sorted[((sorted.length - 1) * 0.75).round()] / 1000.0;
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
    if (state == null || state['decided'] == true) return;
    final active = state['active'] as String? ?? 'impeller';
    // A launch forced by a benchmark flag differs from the saved choice.
    if (active != state['saved']) return;
    final impellerMs = (state['impellerRasterMs'] as num? ?? 0).toDouble();

    var seen = 0;
    final samples = <int>[];
    late final TimingsCallback onTimings;
    onTimings = (List<FrameTiming> timings) {
      for (final t in timings) {
        if (++seen <= skipFrames) continue;
        samples.add(t.rasterDuration.inMicroseconds);
      }
      if (samples.length < sampleFrames) return;
      SchedulerBinding.instance.removeTimingsCallback(onTimings);
      final result = decide(
        active: active,
        p75RasterMs: p75Ms(samples),
        impellerRasterMs: impellerMs,
      );
      if (result == null) return;
      _channel
          .invokeMethod<void>('save', {
            'renderer': result.renderer,
            'decided': result.decided,
            'impellerRasterMs': ?result.impellerRasterMs,
          })
          .catchError((Object _) {});
    };
    SchedulerBinding.instance.addTimingsCallback(onTimings);
  }
}

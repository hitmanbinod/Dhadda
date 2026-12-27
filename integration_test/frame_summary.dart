import 'dart:ui';

double _pct(List<double> sorted, double p) =>
    sorted.isEmpty ? 0 : sorted[((sorted.length - 1) * p).round()];

/// Frame rate, dropped frames and build/raster times of [frames], as printed
/// by the phone benchmarks.
Map<String, Object> frameSummary(List<FrameTiming> frames, double refreshHz) {
  final slot = 1e6 / refreshHz; // microseconds per vsync
  final builds = [for (final f in frames) f.buildDuration.inMicroseconds / 1000]
    ..sort();
  final rasters = [
    for (final f in frames) f.rasterDuration.inMicroseconds / 1000,
  ]..sort();
  var movingMicros = 0;
  var movingFrames = 0;
  var dropped = 0;
  for (var i = 1; i < frames.length; i++) {
    final gap =
        frames[i].timestampInMicroseconds(FramePhase.rasterFinish) -
        frames[i - 1].timestampInMicroseconds(FramePhase.rasterFinish);
    if (gap > 100000) continue; // idle between gestures, not a stutter
    movingMicros += gap;
    movingFrames++;
    dropped += ((gap / slot).round() - 1).clamp(0, 1000);
  }
  double r(double v) => (v * 100).round() / 100;
  return {
    'hz': r(refreshHz),
    'frames': frames.length,
    'fps': movingMicros == 0 ? 0 : r(movingFrames * 1e6 / movingMicros),
    'dropped': dropped,
    'build_avg': r(
      builds.isEmpty ? 0 : builds.reduce((a, b) => a + b) / builds.length,
    ),
    'build_p90': r(_pct(builds, .9)),
    'build_p99': r(_pct(builds, .99)),
    'raster_avg': r(
      rasters.isEmpty ? 0 : rasters.reduce((a, b) => a + b) / rasters.length,
    ),
    'raster_p90': r(_pct(rasters, .9)),
    'raster_p99': r(_pct(rasters, .99)),
  };
}

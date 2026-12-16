import 'dart:async';
import 'dart:ui' show FrameTiming;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

bool _firstFrameHeld = false;
Timer? _firstFrameTimeout;

/// Keeps the system launch screen up instead of drawing an empty first frame:
/// Flutter draws nothing until [releaseFirstFrame], which the shell calls once
/// it can show something real (Home with data, the lock screen, Welcome or the
/// database problem screen). A timeout releases it regardless, so a slow or
/// stuck load can never hold the launch screen forever.
void holdFirstFrame({Duration timeout = const Duration(milliseconds: 1500)}) {
  if (_firstFrameHeld) return;
  _firstFrameHeld = true;
  WidgetsBinding.instance.deferFirstFrame();
  _firstFrameTimeout = Timer(timeout, () {
    startupMark('timeout');
    releaseFirstFrame();
  });
}

/// Lets Flutter draw its first frame. Safe to call any number of times.
void releaseFirstFrame() {
  if (!_firstFrameHeld) return;
  _firstFrameHeld = false;
  _firstFrameTimeout?.cancel();
  _firstFrameTimeout = null;
  startupMark('release');
  WidgetsBinding.instance.allowFirstFrame();
}

/// Cold-start timing: milliseconds from `main()` to each startup step, printed
/// once as one logcat line (`flutter` tag) when Home first shows data:
///
///   Dhadda startup ms: prefs=12 db=140 data=210 ... home=420
///
/// Read it with `adb logcat -s flutter`. Android's own "Displayed ... +Nms"
/// line covers the time before `main()` (process and engine start).
final Stopwatch _clock = Stopwatch();
final List<String> _marks = <String>[];
bool _reported = false;

/// Call first thing in `main()`.
void startupBegin() {
  if (!_clock.isRunning) _clock.start();
}

/// Prints the build and raster times of the first frame Flutter shows, as one
/// more logcat line: `Dhadda first frame ms: build=.. raster=.. total=..`
/// (total = vsync to raster end). Call once the binding exists.
void startupWatchFirstFrame() {
  void onTimings(List<FrameTiming> timings) {
    WidgetsBinding.instance.removeTimingsCallback(onTimings);
    final f = timings.first;
    debugPrint(
      'Dhadda first frame ms: '
      'build=${f.buildDuration.inMilliseconds} '
      'raster=${f.rasterDuration.inMilliseconds} '
      'total=${f.totalSpan.inMilliseconds}',
    );
  }

  WidgetsBinding.instance.addTimingsCallback(onTimings);
}

/// Records [name] at the current time, until the report has been printed.
void startupMark(String name) {
  if (_reported || !_clock.isRunning) return;
  _marks.add('$name=${_clock.elapsedMilliseconds}');
}

/// Prints the marks once, with a final [name] mark.
void startupReport(String name) {
  if (_reported || !_clock.isRunning) return;
  startupMark(name);
  _reported = true;
  debugPrint('Dhadda startup ms: ${_marks.join(' ')}');
}

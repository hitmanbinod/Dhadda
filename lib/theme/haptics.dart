import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'tokens.g.dart';

/// Tiny, always-safe haptic helpers. Web and desktop report nothing and
/// failures never escape into the UI; a missing motor is not an error.
abstract final class Haptics {
  static const MethodChannel _channel = MethodChannel('expense/haptics');

  /// Toggles, chip selection, undo.
  static void selection() {
    // One tick per gesture, even when a control and the screen behind it
    // both ask for it.
    final now = DateTime.now();
    final last = _lastSelection;
    if (last != null && now.difference(last) < _selectionGap) return;
    _lastSelection = now;
    unawaited(_fire(HapticFeedback.selectionClick));
  }

  /// One key of a keypad. Every key ticks, however fast they come.
  static void key() => unawaited(_fire(HapticFeedback.selectionClick));

  static DateTime? _lastSelection;
  static final Duration _selectionGap = Duration(
    milliseconds: DesignTokens.motionSelectionGap.round(),
  );

  /// Tests: forget the last tick so the next one always fires.
  @visibleForTesting
  static void resetForTest() => _lastSelection = null;

  /// Save and delete - the slightly stronger cue.
  static void tap() => unawaited(_fire(HapticFeedback.lightImpact));

  /// An earned moment (an entry saved). The platform's own CONFIRM on
  /// Android 11+, a light impact below that.
  static void confirm() =>
      unawaited(_platform('confirm', fallback: HapticFeedback.lightImpact));

  /// A refusal or removal. The platform's REJECT on Android 11+, a medium
  /// impact below that.
  static void reject() =>
      unawaited(_platform('reject', fallback: HapticFeedback.mediumImpact));

  static Future<void> _platform(
    String method, {
    required Future<void> Function() fallback,
  }) async {
    // Web, desktop and tests have no platform haptics to ask.
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final done = await _channel.invokeMethod<bool>(method);
      if (done == true) return;
    } catch (_) {
      // No handler (older engine, test harness): use the impact below.
    }
    await _fire(fallback);
  }

  static Future<void> _fire(Future<void> Function() effect) async {
    if (kIsWeb) return;
    try {
      await effect();
    } catch (_) {
      // Haptics are decorative; never surface a platform failure.
    }
  }
}

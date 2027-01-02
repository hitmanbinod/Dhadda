import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// What the hand does with the phone: a shake, or laying it face down. Felt
/// only while [listen] asks for one; `MotionBridge.kt` reads the sensor and
/// sends nothing but these two.
abstract final class PhoneMotion {
  static const channel = MethodChannel('expense/motion');

  static (bool, bool) _on = (false, false);

  /// Whether this phone can feel either.
  static Future<bool> supported() async {
    try {
      return await channel.invokeMethod<bool>('supported') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Listens for what has a callback; none of them rests the sensor. The same
  /// answer twice asks nothing.
  static void listen({VoidCallback? onShake, VoidCallback? onFaceDown}) {
    final on = (onShake != null, onFaceDown != null);
    final any = on.$1 || on.$2;
    channel.setMethodCallHandler(
      any
          ? (call) async {
              if (call.method == 'shake') onShake?.call();
              if (call.method == 'faceDown') onFaceDown?.call();
            }
          : null,
    );
    if (on == _on) return;
    _on = on;
    unawaited(
      any ? _call('start', {'shake': on.$1, 'faceDown': on.$2}) : _call('stop'),
    );
  }

  /// One clear buzz. A touch tick is lost on a hand that is still moving.
  static void buzz() => unawaited(_call('buzz'));

  static Future<void> _call(String method, [Object? arguments]) async {
    try {
      await channel.invokeMethod<void>(method, arguments);
    } on PlatformException {
      // No sensor or motor: nothing to feel.
    } on MissingPluginException {
      // Not on a phone.
    }
  }
}

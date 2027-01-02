import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// A shake of the phone, heard only while [listen] is on. `ShakeBridge.kt`
/// tells one from a step or a knock.
abstract final class Shake {
  static const channel = MethodChannel('expense/shake');

  /// The switch in Settings > Security; the app's shell follows it.
  static final ValueNotifier<bool> enabled = ValueNotifier(false);

  static bool _on = false;

  /// Whether this phone can feel one.
  static Future<bool> supported() async {
    try {
      return await channel.invokeMethod<bool>('supported') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Starts or stops the sensor; the same answer twice asks nothing.
  static void listen(bool on, VoidCallback onShake) {
    channel.setMethodCallHandler(
      on
          ? (call) async {
              if (call.method == 'shake') onShake();
            }
          : null,
    );
    if (on == _on) return;
    _on = on;
    unawaited(_call(on ? 'start' : 'stop'));
  }

  static Future<void> _call(String method) async {
    try {
      await channel.invokeMethod<void>(method);
    } on PlatformException {
      // No sensor: nothing will shake.
    } on MissingPluginException {
      // Not on a phone.
    }
  }
}

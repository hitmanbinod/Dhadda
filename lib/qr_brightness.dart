// Part 3 full-screen QR view: raise the window brightness while the card is
// open so a saved bank QR scans in a dark room, then restore it on exit.
// No package needed: the native side already owns the Android window.
import 'package:flutter/services.dart';

class QrBrightness {
  static const MethodChannel _channel = MethodChannel('expense/brightness');

  static Future<void> raise() async {
    try {
      await _channel.invokeMethod<void>('raise');
    } catch (_) {}
  }

  static Future<void> restore() async {
    try {
      await _channel.invokeMethod<void>('restore');
    } catch (_) {}
  }
}

// The "Ask right away" channel, mocked: what the phone would be showing.

import 'dart:convert';

import 'package:expense/sync/ask_alerts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeAsk {
  FakeAsk({this.on = false, this.notify = true, this.sms = true}) {
    askAlerts.reset();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(AskAlerts.channel, _handle);
  }

  bool on, notify, sms;

  /// What "permit" leaves behind.
  bool grantNotify = true, grantSms = true;
  final calls = <String>[];

  /// The notification showing, by tag.
  final showing = <String, Map<Object?, Object?>>{};

  Map<Object?, Object?> get only => showing.values.single;

  static List<String> labels(Map<Object?, Object?> notice) => [
    for (final a in notice['actions']! as List) (a as Map)['label'] as String,
  ];

  /// The job of the button [label].
  static Map<String, dynamic> job(Map<Object?, Object?> notice, String label) =>
      jsonDecode(
            (notice['actions']! as List).cast<Map<Object?, Object?>>()
                    .firstWhere((a) => a['label'] == label)['job']!
                as String,
          )
          as Map<String, dynamic>;

  static void remove() => TestDefaultBinaryMessengerBinding
      .instance
      .defaultBinaryMessenger
      .setMockMethodCallHandler(AskAlerts.channel, null);

  Future<Object?> _handle(MethodCall call) async {
    calls.add(call.method);
    final args = call.arguments as Map<Object?, Object?>?;
    Map<String, Object?> status() => {'on': on, 'notify': notify, 'sms': sms};
    switch (call.method) {
      case 'status':
        return status();
      case 'permit':
        notify = grantNotify;
        sms = grantSms;
        return status();
      case 'setOn':
        on = args!['on']! as bool;
      case 'show':
        showing[args!['tag']! as String] = args;
      case 'cancel':
        showing.remove(args!['tag']);
      case 'cancelAll':
        showing.clear();
      case 'shown':
        return [
          for (final MapEntry(:key, :value) in showing.entries)
            {'tag': key, 'asks': value['asks'], 'undo': value['undo'] == true},
        ];
    }
    return null;
  }
}

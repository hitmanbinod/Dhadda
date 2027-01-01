// The payment-app channel, mocked. Every app and message is made up.

import 'package:expense/sync/pay_apps.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

TestDefaultBinaryMessenger get _messenger =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

const payChannel = MethodChannel('expense/payapps');

/// A phone with no payment-app channel, which is every phone until the listener
/// exists. Unmocked, a call would not answer inside a widget test's fake time.
void noPayApps() {
  payApps.reset();
  _messenger.setMockMessageHandler(payChannel.name, (_) async => null);
}

/// A phone that has the listener.
class FakePhone {
  FakePhone({
    this.agreed = true,
    this.allowed = true,
    this.connected = true,
    this.reconnects = true,
    this.lockable = true,
    this.autostart = 'off',
  }) {
    payApps.reset();
    _messenger.setMockMethodCallHandler(payChannel, _handle);
  }

  bool agreed, allowed, connected, reconnects, lockable;
  String autostart;
  final calls = <String>[];
  final dropped = <String>[];
  final apps = <Map<String, Object?>>[];

  /// Every app that can be opened: package -> name.
  final installed = <String, String>{};
  final waiting = <Map<String, Object?>>[];

  void app(
    String package,
    String label, {
    bool known = true,
    bool chosen = false,
    bool seen = false,
    Uint8List? icon,
  }) => apps.add({
    'package': package,
    'label': label,
    'icon': icon,
    'known': known,
    'chosen': chosen,
    'seen': seen,
  });

  void notice(
    String id,
    String text, {
    String package = 'com.f1soft.esewa',
    String label = 'eSewa',
    String title = '',
    required DateTime date,
  }) => waiting.add({
    'id': id,
    'package': package,
    'label': label,
    'title': title,
    'text': text,
    'dateMs': date.millisecondsSinceEpoch,
  });

  List<String> get left => [for (final n in waiting) n['id']! as String];

  Future<Object?> _handle(MethodCall call) async {
    calls.add(call.method);
    final args = call.arguments as Map<Object?, Object?>?;
    switch (call.method) {
      case 'status':
        return {
          'agreed': agreed,
          'allowed': allowed,
          'connected': connected,
          'lockable': lockable,
          'autostart': autostart,
          'chosen': apps.where((a) => a['chosen'] == true).length,
        };
      case 'agree':
        agreed = true;
      case 'apps':
        return [for (final a in apps) Map<String, Object?>.of(a)];
      case 'choose':
        final package = args!['package']! as String;
        if (!apps.any((a) => a['package'] == package)) {
          app(package, installed[package]!, known: false);
        }
        apps.firstWhere((a) => a['package'] == package)['chosen'] = args['on'];
      case 'installed':
        return [
          for (final MapEntry(:key, :value) in installed.entries)
            {'package': key, 'label': value},
        ];
      case 'waiting':
        return [for (final n in waiting) Map<String, Object?>.of(n)];
      case 'drop':
        final ids = (args!['ids']! as List).cast<String>();
        dropped.addAll(ids);
        waiting.removeWhere((n) => ids.contains(n['id']));
      case 'clear':
        agreed = false;
        waiting.clear();
      case 'reconnect':
        if (reconnects) connected = true;
        return reconnects;
      case 'openAutostart':
        return true;
    }
    return null;
  }
}

/// Two payment apps switched on.
FakePhone twoApps({bool connected = true, bool reconnects = true}) =>
    FakePhone(connected: connected, reconnects: reconnects)
      ..app('com.f1soft.esewa', 'eSewa', chosen: true)
      ..app('com.khalti', 'Khalti', chosen: true);

// Phase 3: the calm "Link to PC" screen and its owning controller.
import 'dart:typed_data';

import 'package:expense/screens/use_on_computer_screen.dart';
import 'package:expense/sync/lan_server.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/lan_crypto.dart';
import 'package:expense/sync/lan_host.dart';
import 'package:expense/sync/lan_store_adapter.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ExpenseStore> readyStore() async {
  SharedPreferences.setMockInitialValues({});
  final store = ExpenseStore();
  await store.load();
  return store;
}

void main() {
  linkTests();
  testWidgets('off state has one primary action and plain words', (tester) async {
    final store = await readyStore();
    final host = LanHostController();
    addTearDown(host.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
          home: UseOnComputerScreen(host: host),
        ),
      ),
    );

    expect(find.text('Link to PC'), findsOneWidget);
    expect(find.text('Use Dhadda on your PC'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
    expect(
      find.text('Phone and PC on the same Wi-Fi').evaluate().isNotEmpty ||
          find.text('Connect to Wi-Fi').evaluate().isNotEmpty,
      isTrue,
    );
    // Active-state instructions stay off the idle screen.
    expect(find.text('1 · On your PC, open'), findsNothing);
    expect(find.text('More ways to sync'), findsNothing);
  });

  test('settings rows keep a stable revision across reads', () async {
    final store = await readyStore();
    final adapter = ExpenseLanDataStore(store);
    final first = adapter.rows().where((r) => r['t'] == 'settings').toList();
    final second = adapter.rows().where((r) => r['t'] == 'settings').toList();
    expect(first, isNotEmpty);
    for (var i = 0; i < first.length; i++) {
      expect(second[i]['ua'], first[i]['ua'],
          reason: '${first[i]['id']} changed ua without a setting change');
    }
  });

  test('controller starts, issues a code and stops cleanly', () async {    final store = await readyStore();
    final host = LanHostController();
    await host.start(store, port: 0);
    try {
      expect(host.running, isTrue);
      expect(host.url, contains('http://'));
      expect(host.code, isNotNull);
      expect(host.code!.length, lanCodeLength);
      final before = host.code;
      expect(host.newCode(), isNot(before));
      expect(host.newCode().length, lanCodeLength);
    } finally {
      await host.stop();
    }
    expect(host.running, isFalse);
    expect(host.code, isNull);
  });
}

/// A host that reports a running link with one trusted PC, without sockets.
class _FakeHost extends LanHostController {
  @override
  bool get running => true;
  @override
  String? get url => 'http://192.168.1.20:8765';
  @override
  String? get code => '123456';
  @override
  DateTime? get codeAt => DateTime.now();
  @override
  String get networkName => 'wlan0';
  @override
  List<LanTrustedDevice> get trusted => [
        LanTrustedDevice(
          id: 'd1',
          name: 'Desk',
          label: 'Chrome on Windows',
          secret: Uint8List(32),
          created: DateTime(2026, 1, 1),
          expires: DateTime(2026, 2, 1),
          pairedAt: DateTime(2026, 1, 1),
          trustedUntil: DateTime(2026, 1, 31),
          lastSeen: DateTime(2026, 1, 1),
        ),
      ];
}

/// A running host whose code expired two minutes ago; newCode refreshes it.
class _ExpiringHost extends _FakeHost {
  DateTime _at = DateTime.now().subtract(const Duration(seconds: 130));
  int renewals = 0;
  @override
  DateTime? get codeAt => _at;
  @override
  String newCode() {
    renewals++;
    _at = DateTime.now();
    notifyListeners();
    return '654321';
  }
}

void linkTests() {
  test('network label never shows a raw interface name', () {
    expect(linkNetworkLabel(''), 'Wi-Fi');
    expect(linkNetworkLabel('wlan0'), 'Wi-Fi');
    expect(linkNetworkLabel('eth0'), 'Wi-Fi');
    expect(linkNetworkLabel('rmnet_data1'), 'Wi-Fi');
    expect(linkNetworkLabel('swlan0'), 'Hotspot');
    expect(linkNetworkLabel('ap0'), 'Hotspot');
    expect(linkNetworkLabel('softap0'), 'Hotspot');
    expect(linkNetworkLabel('Home 5G'), 'Home 5G');
  });

  testWidgets('active state: title, address, and Forget all PCs reachable',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final store = await readyStore();
    final host = _FakeHost();
    addTearDown(host.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
          home: UseOnComputerScreen(host: host),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Link to PC'), findsOneWidget);
    expect(find.text('Ready on Wi-Fi'), findsOneWidget);
    expect(find.text('192.168.1.20:8765'), findsOneWidget);
    expect(find.textContaining('http://'), findsNothing);
    expect(find.text('Pairing code'), findsOneWidget);
    expect(find.text('Scan the PC’s QR'), findsOneWidget);
    expect(find.text('Linked PCs'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Forget all PCs'), 100,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Forget all PCs'), findsOneWidget);
    expect(find.text('Chrome on Windows'), findsOneWidget);
    expect(find.text('Trusted · until Jan 31'), findsOneWidget);
    expect(find.text('Stop linking'), findsOneWidget);
  });

  testWidgets('an expired pairing code is replaced once, not left at 0:00',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final store = await readyStore();
    final host = _ExpiringHost();
    addTearDown(host.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
          home: UseOnComputerScreen(host: host),
        ),
      ),
    );
    await tester.pump();
    expect(host.renewals, 0);
    await tester.pump(const Duration(seconds: 1));
    expect(host.renewals, 1);
    // The fresh code is not renewed again on later ticks.
    await tester.pump(const Duration(seconds: 3));
    expect(host.renewals, 1);
    expect(find.text('New code in 0:00'), findsNothing);
  });

  testWidgets('a linked PC has a three-dots Forget that asks first', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final store = await readyStore();
    final host = _RecordingHost();
    addTearDown(host.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
          home: UseOnComputerScreen(host: host),
        ),
      ),
    );
    await tester.pump();
    await tester.scrollUntilVisible(
      find.byTooltip('More for Chrome on Windows'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byTooltip('More for Chrome on Windows'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('link-forget-d1')));
    await tester.pumpAndSettle();
    expect(find.text('Forget Chrome on Windows'), findsOneWidget);
    expect(host.forgotten, isEmpty);
    await tester.tap(find.widgetWithText(FilledButton, 'Forget'));
    await tester.pumpAndSettle();
    expect(host.forgotten, ['d1']);
  });

  testWidgets('the Allow sheet names the PC; Deny refuses it', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final store = await readyStore();
    final host = _RecordingHost()
      ..pending = [
        {'sid': 's1', 'name': 'Office laptop'},
      ];
    addTearDown(host.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
          home: UseOnComputerScreen(host: host),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Allow this PC?'), findsOneWidget);
    expect(find.text('Office laptop wants to see your expenses.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('link-deny')));
    await tester.pumpAndSettle();
    expect(host.denied, ['s1']);
    expect(host.approved, isEmpty);
  });
}

/// A running host that records what the screen asks of it.
class _RecordingHost extends _FakeHost {
  final forgotten = <String>[];
  final approved = <String>[];
  final denied = <String>[];
  List<Map<String, dynamic>> pending = const [];

  @override
  List<Map<String, dynamic>> get pendingApprovals => pending;
  @override
  Future<void> forget(String deviceId) async => forgotten.add(deviceId);
  @override
  void approve(String sid) => approved.add(sid);
  @override
  void deny(String sid) => denied.add(sid);
}

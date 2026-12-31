import 'package:expense/screens/settings_screen.dart';
import 'package:expense/security.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/file_sync.dart';
import 'package:expense/sync/link_sync.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/version.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pay_apps_support.dart';

/// The regrouped Settings: rows, live Hide amounts, the PIN switch opening the
/// keypad sheet, no Developer row, and the backup file name.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(noPayApps);

  Future<ExpenseStore> pump(
    WidgetTester tester, {
    Map<String, Object> prefs = const {},
  }) async {
    tester.view.physicalSize = const Size(420, 5200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    SharedPreferences.setMockInitialValues(prefs);
    final store = ExpenseStore();
    await store.load();
    final engine = LinkEngine(store);
    addTearDown(engine.stop);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: SettingsScreen(engine: engine),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  Future<void> openBackup(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('settings-backup')));
    await tester.pumpAndSettle();
  }

  testWidgets('rows in the new groups; Developer and the caption are gone', (
    tester,
  ) async {
    await pump(tester);
    for (final label in [
      'Name and avatar',
      'Display currency',
      'Calendar',
      'Appearance',
      'Edit home',
      'Edit insights',
      'Widgets',
      'Payment methods',
      'Auto-category rules',
      'Hide amounts',
      'PIN lock',
      'Automatic tracking',
      'Backup',
      'Link to PC',
      'Private by design',
      'Your data stays on this phone',
      'Licences',
      'Erase all data',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    // The SMS rows are on the tracking page now.
    for (final label in ['SMS import', 'Allowed senders', 'My accounts']) {
      expect(find.text(label), findsNothing, reason: label);
    }
    expect(find.textContaining('Developer'), findsNothing);
    expect(find.textContaining('example.com'), findsNothing);
    expect(find.text('Dhadda $kAppVersion'), findsOneWidget);
    expect(find.text('Built Dec 31, 2026'), findsOneWidget);
    // Change PIN and Fingerprint only appear while the lock is on.
    expect(find.byKey(const Key('settings-change-pin')), findsNothing);
    expect(find.byKey(const Key('settings-fingerprint')), findsNothing);
    expect(find.text('Export backup'), findsNothing);
  });

  testWidgets('Backup opens its own page with every backup row', (
    tester,
  ) async {
    await pump(tester);
    await openBackup(tester);
    for (final label in [
      'Backup',
      'Export backup',
      'Export encrypted backup',
      'Needs a passphrase',
      'Include receipts',
      'Import backup',
      'Import statement',
      'eSewa, or a CSV file from a bank or Dhadda',
      'Receipts',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    await tester.tap(find.byKey(const Key('backup-back')));
    await tester.pumpAndSettle();
    expect(find.text('Export backup'), findsNothing);
    expect(find.text('Link to PC'), findsOneWidget);
  });

  testWidgets('Hide amounts changes the live value', (tester) async {
    final store = await pump(tester);
    expect(store.hideBalance, isFalse);
    await tester.tap(find.byKey(const Key('settings-hide-balance')));
    await tester.pumpAndSettle();
    expect(store.hideBalance, isTrue);
  });

  testWidgets('Include receipts is on, and stays off once switched off', (
    tester,
  ) async {
    final store = await pump(tester);
    expect(store.backupReceipts, isTrue);
    await openBackup(tester);
    await tester.tap(find.byKey(const Key('settings-backup-receipts')));
    await tester.pumpAndSettle();
    expect(store.backupReceipts, isFalse);
    final again = ExpenseStore();
    await again.load();
    expect(again.backupReceipts, isFalse);
  });

  testWidgets('PIN lock switch sets a PIN through the keypad sheet', (
    tester,
  ) async {
    await pump(tester);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-pin-lock')));
    await tester.pumpAndSettle();
    expect(find.text('Set PIN'), findsOneWidget);
    for (final d in '2468'.split('')) {
      await tester.tap(find.text(d));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
    expect(find.text('Repeat PIN'), findsOneWidget);
    for (final d in '2468'.split('')) {
      await tester.tap(find.text(d));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
    expect(find.text('PIN lock enabled.'), findsOneWidget);
    final vault = await PinVault.open();
    expect(vault.verify('2468'), isTrue);
    // Now the lock is on, Change PIN shows.
    expect(find.byKey(const Key('settings-change-pin')), findsOneWidget);
  });

  testWidgets('Allowed senders opens a sheet that adds one', (tester) async {
    final store = await pump(tester);
    await tester.tap(find.byKey(const Key('settings-tracking')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-sms-senders')));
    await tester.pumpAndSettle();
    expect(find.text('Allowed senders'), findsWidgets);
    await tester.enterText(find.byKey(const Key('sms-sender-field')), 'eSewa');
    await tester.tap(find.byKey(const Key('sms-sender-add')));
    await tester.pumpAndSettle();
    expect(store.smsSenders, contains('eSewa'));
  });

  testWidgets('An accent on the Appearance page applies at once', (
    tester,
  ) async {
    final store = await pump(tester);
    await tester.tap(find.byKey(const Key('settings-appearance')));
    await tester.pumpAndSettle();
    expect(find.text('Accent colour'), findsOneWidget);
    await tester.tap(find.byKey(Key('accent-swatch-${0xFFC2185B}')));
    await tester.pumpAndSettle();
    expect(store.accent, 0xFFC2185B);
  });

  test('backup file is dhadda-YYYY-MM-DD.json', () {
    expect(FileSync.fileNameFor(DateTime(2026, 12, 5)), 'dhadda-2026-12-05.json');
  });
}

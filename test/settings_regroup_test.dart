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

  Future<void> openSecurity(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('settings-security')));
    await tester.pumpAndSettle();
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
      'Security',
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
    expect(find.text('Built Jan 2, 2027'), findsOneWidget);
    // On the Security page now.
    for (final label in ['Hide amounts', 'PIN lock', 'Change PIN']) {
      expect(find.text(label), findsNothing, reason: label);
    }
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
    await openSecurity(tester);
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
    await openSecurity(tester);
    // What only makes sense with the lock on is not there without it.
    for (final key in [
      'settings-change-pin',
      'settings-fingerprint',
      'security-lock-after',
      'security-widgets',
    ]) {
      expect(find.byKey(Key(key)), findsNothing, reason: key);
    }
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

    // "Lock after" keeps what is picked; hiding in widgets starts on.
    expect(find.text('Immediately'), findsOneWidget);
    await tester.tap(find.byKey(const Key('security-lock-after')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lock-after-60')));
    await tester.pumpAndSettle();
    expect(find.text('1 minute'), findsOneWidget);
    expect(vault.lockAfter, const Duration(minutes: 1));
    expect(vault.widgetsHidden, isTrue);
    await tester.tap(find.byKey(const Key('security-widgets')));
    await tester.pumpAndSettle();
    expect(vault.widgetsHidden, isFalse);

    // Settings says so without being opened again.
    await tester.tap(find.byKey(const Key('security-back')));
    await tester.pumpAndSettle();
    expect(find.text('PIN lock is on'), findsOneWidget);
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

  testWidgets('Allowed senders: none means all banks, a cross with Undo in '
      'its place, and why a name is refused', (tester) async {
    final store = await pump(tester);
    await tester.tap(find.byKey(const Key('settings-tracking')));
    await tester.pumpAndSettle();
    final row = find.byKey(const Key('settings-sms-senders'));
    Finder inRow(String text) =>
        find.descendant(of: row, matching: find.text(text));
    expect(inRow('All banks'), findsOneWidget);
    await store.setSmsSenders(['GIBL', 'eSewa', 'KHALTI']);
    await tester.pumpAndSettle();
    expect(inRow('3'), findsOneWidget);
    await tester.tap(row);
    await tester.pumpAndSettle();

    double y(String key) => tester.getCenter(find.byKey(Key(key))).dy;
    // Newest first.
    expect(y('sms-sender-KHALTI'), lessThan(y('sms-sender-eSewa')));
    final was = y('sms-sender-eSewa');
    await tester.tap(find.byTooltip('Remove eSewa'));
    await tester.pumpAndSettle();
    expect(store.smsSenders, ['GIBL', 'KHALTI']);
    expect(find.text('eSewa removed'), findsOneWidget);
    expect(y('sms-sender-removed'), was);
    await tester.tap(find.byKey(const Key('sms-sender-undo')));
    await tester.pumpAndSettle();
    expect(store.smsSenders, ['GIBL', 'eSewa', 'KHALTI']);
    expect(y('sms-sender-eSewa'), was);

    final field = find.byKey(const Key('sms-sender-field'));
    final add = find.byKey(const Key('sms-sender-add'));
    for (final (typed, why) in [
      ('N', 'At least 2 letters'),
      ('esewa', 'eSewa is already here'),
    ]) {
      await tester.enterText(field, typed);
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(find.text(why), findsOneWidget);
      expect(store.smsSenders, hasLength(3));
    }
    // Done never drops what was typed, nor closes over a name it refused.
    final done = find.byKey(const Key('sms-senders-done'));
    await tester.tap(done);
    await tester.pumpAndSettle();
    expect(done, findsOneWidget);
    await tester.enterText(field, 'NABIL');
    await tester.tap(done);
    await tester.pumpAndSettle();
    expect(done, findsNothing);
    expect(store.smsSenders.last, 'NABIL');
  });

  testWidgets('a button alone under a sheet reaches both of its edges', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('settings-tracking')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-sms-senders')));
    await tester.pumpAndSettle();
    final done = tester.getRect(find.byKey(const Key('sms-senders-done')));
    final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
    final sheet = width < 640 ? width : 640.0;
    final left = (width - sheet) / 2;
    expect(done.left, left + 20);
    expect(done.right, left + sheet - 20);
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

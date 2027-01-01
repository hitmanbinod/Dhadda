import 'dart:convert';
import 'dart:io';

import 'package:expense/receipts.dart';
import 'package:expense/screens/settings_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/auto_backup.dart';
import 'package:expense/sync/backup_crypto.dart';
import 'package:expense/sync/backup_receipts.dart';
import 'package:expense/sync/link_sync.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Auto backup: one file each time something changed, a problem that is told,
/// and never a save of an app that could not open its data.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('expense/backup');
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late Directory root;
  late List<Map<Object?, Object?>> saves;
  late List<String> calls;
  late String? picked;
  late String found;
  String? fail;

  setUp(() {
    root = Directory.systemTemp.createTempSync('dhadda-auto-');
    saves = [];
    calls = [];
    picked = 'Dhadda';
    found = 'ok';
    fail = null;
    messenger.setMockMethodCallHandler(paths, (_) async => root.path);
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'pickFolder':
          return picked;
        case 'checkFolder':
          return found;
        case 'autoSave':
          if (fail != null) throw PlatformException(code: fail!);
          final args = call.arguments as Map<Object?, Object?>;
          saves.add({
            ...args,
            'text': File(args['path']! as String).readAsStringSync(),
          });
      }
      return true;
    });
    ReceiptStore.debugOverride(
      ReceiptStore(Directory('${root.path}/receipts')),
    );
    SharedPreferences.setMockInitialValues({});
    autoBackup = AutoBackup();
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(paths, null);
    messenger.setMockMethodCallHandler(channel, null);
    ReceiptStore.debugOverride(null);
    root.deleteSync(recursive: true);
  });

  Future<ExpenseStore> ready() async {
    final store = ExpenseStore();
    await store.load();
    return store;
  }

  Future<String> spend(ExpenseStore store, String note) async {
    await store.addTransaction(
      type: 'expense',
      amount: 50,
      categoryId: 'food',
      date: DateTime(2026, 12, 1),
      note: note,
    );
    return store.transactions.firstWhere((t) => t.note == note).id;
  }

  void noCopyLeft() => expect(
    Directory('${root.path}/backup').listSync(),
    isEmpty,
    reason: 'a readable copy was left in the cache',
  );

  test('off at first; saves nothing', () async {
    final store = await ready();
    await autoBackup.save(store);
    expect(autoBackup.on, isFalse);
    expect(calls, isEmpty);
  });

  test('choosing a folder saves at once, then only after a change', () async {
    final store = await ready();
    await spend(store, 'चिया');
    await autoBackup.chooseFolder(store);
    expect(autoBackup.on, isTrue);
    expect(autoBackup.folder, 'Dhadda');
    expect(autoBackup.last, isNotNull);
    expect(saves, hasLength(1));
    expect(
      saves.first['name'],
      matches(r'^dhadda-auto-\d{4}-\d\d-\d\d-\d{6}\.json$'),
    );
    expect(saves.first['day'], matches(r'^\d{4}-\d\d-\d\d$'));
    expect(saves.first['keep'], 7);
    expect(saves.first['text'], store.exportJson());
    expect(saves.first['text'], contains('चिया'));
    noCopyLeft();

    await autoBackup.save(store);
    expect(saves, hasLength(1));

    await spend(store, 'Momo');
    await autoBackup.save(store);
    expect(saves, hasLength(2));

    // The same after a restart.
    autoBackup = AutoBackup();
    await autoBackup.save(store);
    expect(autoBackup.on, isTrue);
    expect(autoBackup.last, isNotNull);
    expect(saves, hasLength(2));
  });

  test('cancelling the folder screen leaves it off', () async {
    picked = null;
    final store = await ready();
    await autoBackup.chooseFolder(store);
    expect(autoBackup.on, isFalse);
    expect(saves, isEmpty);
  });

  test('receipts go in the file, a new one counts as a change', () async {
    final store = await ready();
    final id = await spend(store, 'Tea');
    await autoBackup.chooseFolder(store);
    File('${root.path}/receipts/$id/one.jpg')
      ..createSync(recursive: true)
      ..writeAsBytesSync([1, 2, 3]);
    await autoBackup.save(store);
    expect(saves, hasLength(2));
    final text = saves.last['text']! as String;
    // The same file as Export backup makes.
    expect(text, await backupText(store));
    final parts = await splitBackup(text);
    expect(base64Decode(parts.receipts.single.data), [1, 2, 3]);

    await store.setBackupReceipts(false);
    await autoBackup.save(store);
    expect(saves.last['text'], isNot(contains('one.jpg')));
  });

  test('a problem is kept, and the next good save clears it', () async {
    final store = await ready();
    await autoBackup.chooseFolder(store);
    final last = autoBackup.last;
    for (final (code, problem) in [
      ('GONE', AutoBackupProblem.gone),
      ('FULL', AutoBackupProblem.full),
      ('BACKUP', AutoBackupProblem.failed),
    ]) {
      fail = code;
      await spend(store, code);
      await autoBackup.save(store);
      expect(autoBackup.problem, problem);
      expect(autoBackup.last, last);
      noCopyLeft();
    }
    autoBackup = AutoBackup();
    await autoBackup.check();
    expect(autoBackup.problem, AutoBackupProblem.failed);

    // Nothing changed since: it is still tried again.
    fail = null;
    await autoBackup.save(store);
    expect(autoBackup.problem, isNull);
    expect(saves, hasLength(2));
  });

  test('with a password each file opens only with it', () async {
    final store = await ready();
    final id = await spend(store, 'चिया');
    File('${root.path}/receipts/$id/one.jpg')
      ..createSync(recursive: true)
      ..writeAsBytesSync([1, 2, 3]);
    await autoBackup.chooseFolder(store);
    expect(autoBackup.encrypted, isFalse);

    // Today's readable file is replaced at once, though nothing changed.
    await autoBackup.encrypt(store, 'हिमाल 1');
    expect(saves, hasLength(2));
    expect(saves.last['day'], saves.first['day']);
    expect(saves.last['name'], endsWith('.enc.json'));
    final locked = saves.last['text']! as String;
    expect(BackupCrypto.isEncrypted(locked), isTrue);
    expect(locked, isNot(contains(id)));
    expect(
      await BackupCrypto.decrypt(locked, 'हिमाल 1'),
      await backupText(store),
    );
    await expectLater(
      BackupCrypto.decrypt(locked, 'wrong'),
      throwsFormatException,
    );
    noCopyLeft();

    // Neither the password nor anything readable is kept, and it goes on
    // after a restart without asking.
    final kept = (await SharedPreferences.getInstance()).getString(
      'auto_backup_v1',
    )!;
    expect(kept, isNot(contains('हिमाल')));
    expect(store.exportJson(), isNot(contains('"salt"')));
    autoBackup = AutoBackup();
    await autoBackup.save(store);
    expect(saves, hasLength(2));
    await spend(store, 'Momo');
    await autoBackup.save(store);
    expect(saves, hasLength(3));
    final next = saves.last['text']! as String;
    expect(jsonDecode(next)['nonce'], isNot(jsonDecode(locked)['nonce']));
    expect(await BackupCrypto.decrypt(next, 'हिमाल 1'), contains('Momo'));

    // Off: nothing is written until the app is left again.
    await autoBackup.stopEncrypting();
    expect(saves, hasLength(3));
    await autoBackup.save(store);
    expect(saves.last['text'], await backupText(store));
    expect(saves.last['name'], isNot(contains('.enc')));
  });

  test('a password set during a save leaves no readable file last', () async {
    final store = await ready();
    await autoBackup.chooseFolder(store);
    await spend(store, 'One');
    final plain = autoBackup.save(store);
    await autoBackup.encrypt(store, 'pw');
    await plain;
    expect(autoBackup.saving, isFalse);
    expect(BackupCrypto.isEncrypted(saves.last['text']! as String), isTrue);
  });

  test('Erase all data forgets the password too', () async {
    final store = await ready();
    await autoBackup.chooseFolder(store);
    await autoBackup.encrypt(store, 'pw');
    await store.eraseAll();
    expect(autoBackup.encrypted, isFalse);
    autoBackup = AutoBackup();
    await autoBackup.check();
    expect(autoBackup.encrypted, isFalse);
  });

  test('a missing folder or file is noticed without a change', () async {
    final store = await ready();
    await autoBackup.chooseFolder(store);
    found = 'gone';
    await autoBackup.check();
    expect(autoBackup.problem, AutoBackupProblem.gone);
    found = 'empty';
    await autoBackup.check();
    expect(autoBackup.problem, isNull);
    await autoBackup.save(store);
    expect(saves, hasLength(2));
  });

  test('an unopened database is never saved', () async {
    final store = await ready();
    await autoBackup.chooseFolder(store);
    store.databaseProblem = 'x';
    await spend(store, 'Tea');
    await autoBackup.save(store);
    expect(saves, hasLength(1));
  });

  test('a change during a save gets its own save', () async {
    final store = await ready();
    await autoBackup.chooseFolder(store);
    await spend(store, 'One');
    final first = autoBackup.save(store);
    await spend(store, 'Two');
    await autoBackup.save(store);
    await first;
    expect(saves.last['text'], contains('Two'));
  });

  test('Erase all data switches it off and lets go of the folder', () async {
    final store = await ready();
    await autoBackup.chooseFolder(store);
    await store.eraseAll();
    expect(autoBackup.on, isFalse);
    expect(autoBackup.folder, isEmpty);
    expect(calls, contains('forgetFolder'));
    autoBackup = AutoBackup();
    await autoBackup.save(store);
    expect(autoBackup.on, isFalse);
    expect(saves, hasLength(1));
  });

  testWidgets('Settings: the switch, the folder and a problem', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      tester.view.physicalSize = const Size(393, 5200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final store = (await tester.runAsync(ready))!;
      final engine = LinkEngine(store);
      addTearDown(engine.stop);
      await tester.pumpWidget(
        ChangeNotifierProvider<ExpenseStore>.value(
          value: store,
          child: MaterialApp(
            theme: AppTheme.build(null, Brightness.dark),
            home: SettingsScreen(engine: engine),
          ),
        ),
      );
      // The save is real file work: wait for [done], then for the page.
      Future<void> settle([bool Function()? done]) async {
        for (var i = 0; i < 100; i++) {
          if (i > 5 && (done == null || done())) break;
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await settle();
      await tester.tap(find.byKey(const Key('settings-backup')));
      await settle();
      expect(find.text('To a folder you choose'), findsOneWidget);
      expect(find.text('Backup folder'), findsNothing);

      await tester.tap(find.byKey(const Key('settings-auto-backup')));
      await settle(() => autoBackup.last != null && !autoBackup.saving);
      expect(find.textContaining('Last backup today, '), findsOneWidget);
      expect(find.text('Backup folder'), findsOneWidget);
      expect(find.text('Dhadda'), findsWidgets);

      // A password: asked twice, and the switch stays off when cancelled.
      final lock = find.byKey(const Key('settings-auto-backup-encrypt'));
      expect(find.text('Protect them with a password'), findsOneWidget);
      await tester.tap(lock);
      await settle();
      expect(find.textContaining('nobody can open them'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await settle();
      expect(autoBackup.encrypted, isFalse);
      await tester.tap(lock);
      await settle();
      for (final field in ['first', 'second']) {
        await tester.enterText(
          find.byKey(Key('backup-password-$field')),
          'himal',
        );
      }
      await tester.pump();
      await tester.tap(find.byKey(const Key('backup-password-save')));
      await settle(
        () =>
            autoBackup.encrypted &&
            !autoBackup.saving &&
            saves.last['name'].toString().endsWith('.enc.json'),
      );
      expect(find.text('Your password opens them'), findsOneWidget);
      await tester.tap(lock);
      await settle();
      expect(autoBackup.encrypted, isFalse);

      found = 'gone';
      await tester.runAsync(autoBackup.check);
      await settle();
      expect(find.text('Folder not found. Choose it again.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('settings-auto-backup')));
      await settle();
      expect(find.text('Backup folder'), findsNothing);

      // Back on without asking for the folder again.
      await tester.tap(find.byKey(const Key('settings-auto-backup')));
      // Its save must be over, or the check below is skipped.
      await settle(() => !autoBackup.saving);
      expect(calls.where((c) => c == 'pickFolder'), hasLength(1));

      // A problem also shows on the row in Settings.
      await tester.runAsync(autoBackup.check);
      await settle();
      await tester.tap(find.byKey(const Key('backup-back')));
      await settle(
        () => find
            .text('Folder not found. Choose it again.')
            .evaluate()
            .isNotEmpty,
      );
      expect(find.byKey(const Key('settings-backup')), findsOneWidget);
      expect(find.text('Folder not found. Choose it again.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

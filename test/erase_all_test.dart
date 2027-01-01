// Erase all: the files outside the database, and what stays in it.
import 'dart:io';

import 'package:drift/native.dart';
import 'package:expense/data/app_db.dart';
import 'package:expense/data/db_recovery_io.dart';
import 'package:expense/data/drift_domain_store.dart';
import 'package:expense/models.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/capture_sort.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _uuid = '0f8fad5b-d9cb-469f-a165-70867728950e';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('dhadda_erase');
    debugOwnerDirs = (docs: '${root.path}/docs', cache: '${root.path}/cache');
  });
  tearDown(() {
    debugOwnerDirs = null;
    root.deleteSync(recursive: true);
  });

  File make(String path) => File('${root.path}/$path')
    ..createSync(recursive: true)
    ..writeAsStringSync('x');

  List<File> owned() => [
    for (final path in [
      'docs/dhadda.pre-round3.sqlite',
      'docs/dhadda.pre-ledger.sqlite',
      'docs/dhadda.pre-v17.sqlite',
      'docs/dhadda.pre-v17.sqlite-journal',
      'docs/dhadda.corrupt-20261226101010123456.sqlite',
      'docs/avatar_1766000000000000.png',
      'cache/share_plus/dhadda-2026-12-26.json',
      'cache/backup/dhadda-2026-12-30.json',
      'cache/file_picker/1766000000000/backup.json',
      'cache/$_uuid/dhadda.csv',
      'cache/${_uuid}123456.jpg',
      'cache/scaled_photo.jpg',
    ])
      make(path),
  ];

  List<File> others() => [
    for (final path in [
      'docs/dhadda.sqlite',
      'docs/notes.txt',
      'docs/avatar_me.png',
      'docs/other/avatar_1.png',
      'cache/unrelated.bin',
      'cache/other/file.json',
      'avatar_2.png',
    ])
      make(path),
  ];

  test('deletes its own files and nothing else', () async {
    final gone = owned(), kept = others();
    await deleteOwnerFiles();
    expect([for (final f in gone) if (f.existsSync()) f.path], isEmpty);
    expect([for (final f in kept) if (!f.existsSync()) f.path], isEmpty);
  });

  test('missing files and folders are fine', () async {
    await deleteOwnerFiles();
    make('docs/avatar_1.png');
    await deleteOwnerFiles();
    expect(File('${root.path}/docs/avatar_1.png').existsSync(), isFalse);
  });

  test('eraseAll removes them', () async {
    SharedPreferences.setMockInitialValues({});
    final s = ExpenseStore();
    await s.load();
    final gone = owned();
    final kept = make('docs/notes.txt');
    await s.rememberPayment('expense', 'acct_card');
    expect(s.startingPayment('expense').id, 'acct_card');
    await s.eraseAll();
    expect(s.startingPayment('expense').id, 'acct_cash');
    expect([for (final f in gone) if (f.existsSync()) f.path], isEmpty);
    expect(kept.existsSync(), isTrue);
  });

  test('the database keeps no rows, and no trace of them', () async {
    SharedPreferences.setMockInitialValues({});
    final file = File('${root.path}/live.sqlite');
    final db = DriftDomainStore(AppDb(NativeDatabase(file)));
    final s = ExpenseStore(domainOverride: db);
    await s.load();
    const mark = 'zebra-marker-entry';
    await s.saveCaptured(
      entries: [
        for (var i = 0; i < 60; i++)
          Txn(
            id: '$mark-$i',
            type: 'expense',
            amount: 10,
            categoryId: 'other',
            date: 0,
            note: mark,
            mode: 'bank',
          ),
      ],
      records: const [
        CaptureRecord(
          id: 'r',
          textKey: 't',
          refKey: '',
          amount: 10,
          isIncome: false,
          date: 0,
          txnId: 'x',
          status: 'added',
        ),
      ],
    );
    bool traced() =>
        String.fromCharCodes(file.readAsBytesSync()).contains(mark);
    expect(traced(), isTrue);

    await s.eraseAll();
    final left = await db.loadDomain();
    expect(left.transactions, isEmpty);
    expect(left.captures, isEmpty);
    expect(left.groups, isEmpty);
    expect(left.qrCards, isEmpty);
    expect(traced(), isFalse);
    await db.close();
  });
}

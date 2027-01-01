// A change is saved whole or not at all, and a failure is told; the database
// is copied before an upgrade; one that will not open can be restored.
import 'dart:io';

import 'package:drift/native.dart';
import 'package:expense/app_paths.dart';
import 'package:expense/data/app_db.dart';
import 'package:expense/data/db_recovery.dart';
import 'package:expense/data/drift_domain_store.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/lan_store_adapter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite3;

final _day = DateTime(2026, 12, 20);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('a change that cannot be saved', () {
    late AppDb db;
    late ExpenseStore store;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      db = AppDb(NativeDatabase.memory());
      store = ExpenseStore(domainOverride: DriftDomainStore(db));
      await store.load();
    });
    tearDown(() => db.close());

    /// Every [what] on [table] fails from now on, as on a full phone.
    Future<void> refuse(String what, String table) => db.customStatement(
      'CREATE TRIGGER refuse_$table BEFORE $what ON $table '
      "BEGIN SELECT RAISE(ABORT, 'full'); END",
    );

    Future<String> addEntry() async {
      await store.addTransaction(
        type: 'expense',
        amount: 120,
        categoryId: 'food',
        date: _day,
      );
      return store.transactions.first.id;
    }

    test('a loan: false, nothing kept, told once', () async {
      await refuse('INSERT', 'loans');
      expect(
        await store.addLoan(person: 'Asha', amount: 500, date: _day),
        isFalse,
      );
      expect(store.loans, isEmpty);
      expect(store.saveFailures.value, 1);
    });

    test('a saved one answers true and tells nothing', () async {
      expect(
        await store.addLoan(person: 'Asha', amount: 500, date: _day),
        isTrue,
      );
      expect(store.saveFailures.value, 0);
    });

    test('a delete cut short leaves no tombstone behind', () async {
      final id = await addEntry();
      await refuse('DELETE', 'transactions');
      expect(await store.deleteTransaction(id), isFalse);
      expect(store.transactions.single.id, id);
      // The tombstone is written first. Left behind, the next sync would
      // delete an entry the owner was told is still there.
      final backend = DriftDomainStore(db);
      expect(await backend.loadTombstones(), isEmpty);
      expect((await backend.loadDomain()).transactions.single.id, id);
    });

    test('a category keeps its emoji, an account stays selected', () async {
      final cat = await store.addCategory('Snacks');
      await store.setCategoryEmoji(cat, '🍿');
      final book = await store.addLedger('Trip');
      await store.setCurrentLedger(book);
      await refuse('INSERT', 'tombstones');
      expect(await store.deleteCategory(cat), isFalse);
      expect(store.categoryEmoji[cat], '🍿');
      expect(await store.deleteLedger(book), isFalse);
      expect(store.currentLedgerId, book);
    });

    test('new categories, events and groups have no id', () async {
      for (final t in ['categories', 'projects', 'groups']) {
        await refuse('INSERT', t);
      }
      expect(await store.addCategory('Snacks'), isEmpty);
      expect(await store.addProject('Trek', ''), isEmpty);
      expect(await store.addGroup('Trip'), isEmpty);
      expect(store.saveFailures.value, 3);
    });

    test('the computer is not told ok, so it sends it again', () async {
      final data = ExpenseLanDataStore(store);
      Map<String, dynamic> row(String id) => {
        't': 'txn',
        'id': id,
        'ua': DateTime.now().millisecondsSinceEpoch + 100000,
        'device_id': 'web',
        'd': 0,
        'data': {
          'id': id,
          'type': 'expense',
          'amount': 5,
          'categoryId': 'food',
          'date': _day.millisecondsSinceEpoch,
          'note': '',
          'mode': 'cash',
        },
      };
      await data.applyRows([row('web-1')]);
      expect(store.transactions.single.id, 'web-1');
      await refuse('INSERT', 'transactions');
      await expectLater(data.applyRows([row('web-2')]), throwsStateError);
      expect(store.transactions.single.id, 'web-1');
    });
  });

  group('the database file', () {
    late Directory dir;
    File at(String name) => File('${dir.path}/$name');

    setUp(() {
      dir = Directory.systemTemp.createTempSync('dhadda_safety');
      readLaunchArgs(['$kDocsArgPrefix${dir.path}']);
      debugForgetDocsDir();
    });
    tearDown(() {
      debugForgetDocsDir();
      dir.deleteSync(recursive: true);
    });

    void makeDb(int version, {String name = 'dhadda.sqlite'}) {
      final raw = sqlite3.sqlite3.open(at(name).path);
      raw.execute('CREATE TABLE t (v INTEGER)');
      raw.execute('PRAGMA user_version = $version');
      raw.close();
    }

    test('is copied once before an upgrade, with its journal', () async {
      makeDb(16);
      at('dhadda.sqlite-journal').writeAsStringSync('cut short');
      final copy = await backupDatabaseBeforeUpgrade(17);
      expect(copy, endsWith('dhadda.pre-v17.sqlite'));
      expect(at('dhadda.pre-v17.sqlite-journal').existsSync(), isTrue);
      expect(at('dhadda.pre-v17.sqlite.part').existsSync(), isFalse);
      // An upgrade cut short has changed the file: the copy stays.
      expect(await backupDatabaseBeforeUpgrade(17), isEmpty);
    });

    test('is not copied when new, up to date or not a database', () async {
      expect(await backupDatabaseBeforeUpgrade(17), isEmpty);
      makeDb(17);
      expect(await backupDatabaseBeforeUpgrade(17), isEmpty);
      at('dhadda.sqlite').writeAsStringSync('x' * 200);
      expect(await backupDatabaseBeforeUpgrade(17), isEmpty);
      expect(await databaseCopies(), isEmpty);
    });

    test('keeps the two newest copies', () async {
      for (final to in [9, 10, 11]) {
        if (at('dhadda.sqlite').existsSync()) at('dhadda.sqlite').deleteSync();
        makeDb(to - 1);
        expect(await backupDatabaseBeforeUpgrade(to), isNotEmpty);
      }
      expect(
        {for (final c in await databaseCopies()) c.name},
        {'dhadda.pre-v10.sqlite', 'dhadda.pre-v11.sqlite'},
      );
    });

    /// A phone with an entry, a loan and a group, then closed.
    Future<String> phoneWithData() async {
      SharedPreferences.setMockInitialValues({});
      final s = ExpenseStore()..debugOpenDomain = DriftDomainStore.open;
      await s.load();
      await s.addTransaction(
        type: 'expense',
        amount: 120,
        categoryId: 'food',
        date: _day,
        note: 'Momo',
      );
      await s.addLoan(person: 'Asha', amount: 500, date: _day);
      await s.addGroup('Trip', memberNames: ['Binod']);
      final json = s.exportJson();
      await s.debugCloseDomain();
      return json;
    }

    Future<ExpenseStore> openBroken() async {
      at('dhadda.sqlite').writeAsStringSync('not a database ' * 400);
      final s = ExpenseStore()..debugOpenDomain = DriftDomainStore.open;
      await s.load();
      expect(s.databaseProblem, isNotEmpty);
      expect(s.loaded, isFalse);
      return s;
    }

    void expectAllThere(ExpenseStore s) {
      expect(s.databaseProblem, isEmpty);
      expect(s.loaded, isTrue);
      expect(s.transactions.single.note, 'Momo');
      expect(s.loans.single.person, 'Asha');
      expect(s.groups.single.name, 'Trip');
    }

    test('restores from a backup file, groups too, and stays', () async {
      final json = await phoneWithData();
      var s = await openBroken();
      final bad = at('dhadda.sqlite').readAsBytesSync();
      // Nothing may read a tracker that is half restored.
      final seen = <bool>[];
      s.addListener(() {
        if (s.databaseProblem.isEmpty) seen.add(s.transactions.isNotEmpty);
      });
      expect(await s.restoreAfterDatabaseProblem(json: json), isTrue);
      expectAllThere(s);
      expect(seen, isNot(contains(false)));
      expect(at(s.lastQuarantinedDb).readAsBytesSync(), bad);
      expect(await hasDatabaseAside(), isTrue);
      await s.debugCloseDomain();
      s = ExpenseStore()..debugOpenDomain = DriftDomainStore.open;
      await s.load();
      expectAllThere(s);
      await s.debugCloseDomain();
    });

    test('restores from the copy made before an upgrade', () async {
      await phoneWithData();
      at('dhadda.sqlite').copySync(at('dhadda.pre-v17.sqlite').path);
      final s = await openBroken();
      final copy = (await s.keptCopies()).single;
      expect(await s.restoreAfterDatabaseProblem(file: copy.file), isTrue);
      expectAllThere(s);
      expect(at(copy.file).existsSync(), isTrue);
      await s.debugCloseDomain();
    });

    test('a backup that cannot be used changes nothing', () async {
      final good = await phoneWithData();
      makeDb(16, name: 'dhadda.pre-v17.sqlite');
      final s = await openBroken();
      final bad = at('dhadda.sqlite').readAsBytesSync();
      for (final json in ['', 'nonsense', '{}', '{"version":1}']) {
        expect(await s.restoreAfterDatabaseProblem(json: json), isFalse);
      }
      // No new database can be made, as on a full phone.
      s.debugOpenDomain = () => Future.error(StateError('full'));
      expect(await s.restoreAfterDatabaseProblem(json: good), isFalse);
      s.debugOpenDomain = DriftDomainStore.open;
      // A real database, but not one of Dhadda's.
      expect(
        await s.restoreAfterDatabaseProblem(file: 'dhadda.pre-v17.sqlite'),
        isFalse,
      );
      expect(s.databaseProblem, isNotEmpty);
      expect(s.loaded, isFalse);
      expect(at('dhadda.sqlite').readAsBytesSync(), bad);
      expect(await hasDatabaseAside(), isFalse);
    });
  });
}

// What Dhadda remembers of bank messages: saving, Undo, backups, erase, the
// settings beside them and the upgrade from schema v16. File-backed Drift and
// mocked prefs; made-up data only.
import 'dart:io';

import 'package:drift/drift.dart' show Migrator;
import 'package:drift/native.dart';
import 'package:expense/data/app_db.dart';
import 'package:expense/data/domain_store.dart';
import 'package:expense/data/drift_domain_store.dart';
import 'package:expense/models.dart';
import 'package:expense/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite3;

late Directory _dir;
var _files = 0;
final _open = <DriftDomainStore>[];

DriftDomainStore _db([File? file]) {
  final d = DriftDomainStore(
    AppDb(NativeDatabase(file ?? File('${_dir.path}/d${_files++}.sqlite'))),
  );
  _open.add(d);
  return d;
}

/// Fails the captured write after its entries went in.
class _Failing extends DriftDomainStore {
  _Failing(super.db);
  bool fail = false;

  @override
  Future<void> saveCaptured({
    List<CapturedEntry> entries = const [],
    List<CaptureRecord> records = const [],
    List<TombEntry> removed = const [],
  }) => db.transaction(() async {
    await super.saveCaptured(
      entries: entries,
      records: records,
      removed: removed,
    );
    if (fail) throw StateError('disk full');
  });
}

Future<ExpenseStore> _store(DomainStore? backend) async {
  SharedPreferences.setMockInitialValues({});
  final s = ExpenseStore(domainOverride: backend);
  await s.load();
  return s;
}

Txn _txn(String id, {double amount = 250, String type = 'expense'}) => Txn(
  id: id,
  type: type,
  amount: amount,
  categoryId: 'other',
  date: DateTime(2026, 9, 1).millisecondsSinceEpoch,
  note: '',
  mode: 'bank',
  projectId: '',
  merchant: 'Tea Shop',
);

CaptureRecord _rec(
  String id, {
  String txnId = '',
  String status = 'added',
  String refKey = '',
}) => CaptureRecord(
  id: id,
  textKey: 'text-$id',
  refKey: refKey,
  amount: 250,
  isIncome: false,
  date: DateTime(2026, 9, 1).millisecondsSinceEpoch,
  txnId: txnId,
  status: status,
);

Future<bool> _save(ExpenseStore s, String id, {String? record}) =>
    s.saveCaptured(
      entries: [_txn(id)],
      records: [_rec(record ?? 'r-$id', txnId: id)],
    );

void main() {
  setUp(() async => _dir = await Directory.systemTemp.createTemp('capture_'));
  tearDown(() async {
    for (final d in _open) {
      try {
        await d.close();
      } catch (_) {}
    }
    _open.clear();
    try {
      await _dir.delete(recursive: true);
    } catch (_) {}
  });

  group('saving', () {
    test('entry and record are written together and survive', () async {
      final db = _db();
      final s = await _store(db);
      expect(await _save(s, 't1'), isTrue);
      final saved = await db.loadDomain();
      expect(saved.transactions.single.id, 't1');
      expect(saved.captures, [_rec('r-t1', txnId: 't1')]);
      expect((await db.loadRecordMeta())['txn/t1']!.rev, 1);
      expect(s.recentMerchants.single.name, 'Tea Shop');
    });

    test('a batch notes merchants as one by one would, told once', () async {
      const names = ['  Tea   Shop ', 'tea shop', 'Cafe', '', 'CAFE', 'Mart'];
      final entries = [
        for (var i = 0; i < names.length; i++)
          Txn(
            id: 't$i',
            type: 'expense',
            amount: 10,
            categoryId: 'other',
            date: DateTime(2026, 9, 1 + (i * 3) % 7).millisecondsSinceEpoch,
            note: '',
            mode: 'bank',
            projectId: '',
            merchant: names[i],
          ),
      ];
      List<String> state(ExpenseStore s) => [
        for (final m in s.merchants)
          '${m.name}|${m.useCount}|${m.lastUsedAt}',
      ];
      final single = await _store(null);
      // The order the batch is handed over in.
      for (final t in entries) {
        await single.rememberMerchant(t.merchant, at: t.dateTime);
      }
      final batch = await _store(_db());
      var told = 0;
      batch.addListener(() => told++);
      await batch.saveCaptured(
        entries: entries,
        records: [for (final t in entries) _rec('r-${t.id}', txnId: t.id)],
      );
      expect(state(batch), state(single));
      expect(told, 1);
      final reopened = ExpenseStore(domainOverride: _db());
      await reopened.load();
      // Loading lists the most recent first.
      expect(state(reopened), unorderedEquals(state(single)));
    });

    test('a second tap on Add adds nothing', () async {
      final s = await _store(_db());
      final both = await Future.wait([
        _save(s, 't1', record: 'r'),
        _save(s, 't2', record: 'r'),
      ]);
      expect(both, [true, true]);
      expect(await _save(s, 't3', record: 'r'), isTrue);
      expect(s.transactions.map((t) => t.id), ['t1']);
      expect(s.captures.single.txnId, 't1');
    });

    test('the same reference in a stale batch adds nothing', () async {
      final s = await _store(_db());
      Future<bool> add(String id) => s.saveCaptured(
        entries: [_txn(id)],
        records: [_rec('r-$id', txnId: id, refKey: 'ref')],
      );
      await add('t1');
      await add('t2');
      expect(s.transactions.map((t) => t.id), ['t1']);
    });

    test('a moved message can still be added afterwards', () async {
      final s = await _store(_db());
      await s.saveCaptured(
        entries: const [],
        records: [_rec('r', status: 'moved')],
      );
      await _save(s, 't1', record: 'r');
      expect(s.transactions.single.id, 't1');
      expect(s.captures.single.status, 'added');
    });

    test('a failed write leaves neither entry nor record', () async {
      final db = _Failing(
        AppDb(NativeDatabase(File('${_dir.path}/f.sqlite'))),
      );
      _open.add(db);
      final s = await _store(db);
      final shop = await s.addAccount('Shop bank', 'bank');
      db.fail = true;
      expect(await _save(s, 't1'), isFalse);
      expect(s.transactions, isEmpty);
      expect(s.captures, isEmpty);
      expect(s.accounts.map((a) => a.id), contains(shop));
      expect((await db.loadDomain()).transactions, isEmpty);
      expect((await db.loadDomain()).captures, isEmpty);
    });

    test('the prefs backend keeps them across a restart', () async {
      final s = await _store(null);
      await _save(s, 't1');
      final again = ExpenseStore();
      await again.load();
      expect(again.transactions.single.id, 't1');
      expect(again.captures, [_rec('r-t1', txnId: 't1')]);
    });
  });

  group('undo', () {
    test('removes only the batch and holds its records', () async {
      final db = _db();
      final s = await _store(db);
      await _save(s, 't1');
      await s.addTransaction(
        type: 'expense',
        amount: 5,
        categoryId: 'other',
        date: DateTime(2026, 9, 2),
        id: 'typed',
      );
      await s.updateTransaction('t1', amount: 999);
      expect(await s.undoCaptured(['t1']), isTrue);
      expect(s.transactions.map((t) => t.id), ['typed']);
      expect(s.captures.single.status, 'held');
      expect(s.captures.single.txnId, '');
      final saved = await db.loadDomain();
      expect(saved.transactions.map((t) => t.id), ['typed']);
      expect(saved.captures, s.captures);
      expect((await db.loadTombstones()).map((t) => t.id), ['t1']);
    });

    test('after a delete by hand leaves the record alone', () async {
      final s = await _store(_db());
      await _save(s, 't1');
      await s.deleteTransaction('t1');
      expect(await s.undoCaptured(['t1']), isTrue);
      expect(s.captures, [_rec('r-t1', txnId: 't1')]);
    });

    test('a failed undo changes nothing', () async {
      final db = _Failing(
        AppDb(NativeDatabase(File('${_dir.path}/u.sqlite'))),
      );
      _open.add(db);
      final s = await _store(db);
      await _save(s, 't1');
      db.fail = true;
      expect(await s.undoCaptured(['t1']), isFalse);
      expect(s.transactions.single.id, 't1');
      expect(s.captures.single.status, 'added');
      expect((await db.loadDomain()).transactions.single.id, 't1');
      expect(await db.loadTombstones(), isEmpty);
    });
  });

  group('backups and sync', () {
    test('codes go into backups but not into any sync payload', () async {
      final s = await _store(_db());
      expect(s.exportJson(), isNot(contains('"captures"')));
      await _save(s, 't1');
      expect(Snapshot.decode(s.exportJson()).captures, s.captures);
      expect(s.exportJson(captures: false), isNot(contains('r-t1')));
      expect(s.exportSnapshotV2(), isNot(contains('r-t1')));
    });

    for (final (name, restore)
        in <(String, Future<String> Function(ExpenseStore, String))>[
          ('restore', (s, raw) => s.importSnapshotString(raw, force: true)),
          ('file import', (s, raw) => s.importFilePayload(raw)),
        ]) {
      test('$name on an empty phone brings them', () async {
        final a = await _store(_db());
        await _save(a, 't1');
        await a.saveCaptured(
          entries: const [],
          records: [_rec('m', status: 'moved')],
        );
        final raw = a.exportJson();
        final db = _db();
        final b = await _store(db);
        await restore(b, raw);
        expect(b.captures, unorderedEquals(a.captures));
        expect((await db.loadDomain()).captures, unorderedEquals(a.captures));
      });
    }

    test('an old backup drops records of the entries it removes', () async {
      final s = await _store(_db());
      final old = s.exportJson();
      await _save(s, 'gone');
      await s.deleteTransaction('gone'); // deleted by hand: stays remembered
      await _save(s, 'replaced');
      await s.saveCaptured(
        entries: const [],
        records: [_rec('m', status: 'moved')],
      );
      await s.importSnapshotString(old, force: true);
      expect(s.captures.map((r) => r.id), unorderedEquals(['r-gone', 'm']));
    });

    test('erase all clears them and the settings', () async {
      final db = _db();
      final s = await _store(db);
      await _save(s, 't1');
      await s.setSmsMode('auto');
      await s.rememberAccount('98XXXX0002', mine: true);
      await s.rememberAccount('1234', mine: false);
      s.smsToCheck = 3;
      await s.eraseAll();
      expect(s.captures, isEmpty);
      expect((await db.loadDomain()).captures, isEmpty);
      expect(s.smsAutoSince, 0);
      expect(s.ownAccounts, isEmpty);
      expect(s.notOwnAccounts, isEmpty);
      expect(s.smsToCheck, 0);
    });
  });

  group('settings', () {
    test('the switch-on time moves each time Auto is switched on', () async {
      final s = await _store(null);
      expect(s.smsAutoSince, 0);
      final before = DateTime.now().millisecondsSinceEpoch;
      await s.setSmsMode('auto');
      expect(s.smsAutoSince, greaterThanOrEqualTo(before));
      await s.setSmsAutoSince(5);
      await s.setSmsMode('auto');
      expect(s.smsAutoSince, 5);
      await s.setSmsMode('manual');
      await s.setSmsMode('auto');
      expect(s.smsAutoSince, greaterThanOrEqualTo(before));
    });

    test('a number is mine or not mine, once, and is remembered', () async {
      final s = await _store(null);
      await s.rememberAccount('98XXXX-0002', mine: false);
      await s.rememberAccount('98****0002', mine: true);
      await s.rememberAccount('98****0002', mine: true);
      await s.rememberAccount('  ', mine: true);
      expect(s.ownAccounts, ['98****0002']);
      expect(s.notOwnAccounts, isEmpty);
      final again = ExpenseStore();
      await again.load();
      expect(again.ownAccounts, ['98****0002']);
    });

    test('a bank without a number is kept by its name', () async {
      final s = await _store(null);
      await s.rememberBank(' Sample Bank Ltd. ', mine: false);
      await s.rememberBank('SAMPLE BANK LTD.', mine: true);
      await s.rememberBank('  ', mine: true);
      expect(s.ownAccounts, ['SAMPLE BANK LTD.']);
      expect(s.notOwnAccounts, isEmpty);
    });

    test('the count to check notifies only on a change', () async {
      final s = await _store(null);
      var told = 0;
      s.addListener(() => told++);
      s.smsToCheck = 2;
      s.smsToCheck = 2;
      expect(told, 1);
    });
  });

  group('moved after all', () {
    test('the entry goes, its record is moved, and Undo puts both back',
        () async {
      final db = _db();
      final s = await _store(db);
      await _save(s, 't1');
      expect(s.capturesOf('t1'), [_rec('r-t1', txnId: 't1')]);
      final move = (await s.moveCaptured('t1'))!;
      expect(s.transactions, isEmpty);
      var saved = await db.loadDomain();
      expect(saved.transactions, isEmpty);
      expect(saved.captures, [_rec('r-t1', status: 'moved')]);

      expect(await s.undoMove(move), isTrue);
      expect(s.transactions.single.id, 't1');
      saved = await db.loadDomain();
      expect(saved.transactions.single.id, 't1');
      expect(saved.captures, [_rec('r-t1', txnId: 't1')]);
      expect(await db.loadTombstones(), isEmpty);
    });

    test('a typed or split entry stays', () async {
      final s = await _store(null);
      await _save(s, 't1');
      await s.addTransaction(
        type: 'expense',
        amount: 5,
        categoryId: 'other',
        date: DateTime(2026, 9, 2),
        note: '',
        mode: 'cash',
      );
      final typed = s.transactions.firstWhere((t) => t.id != 't1').id;
      expect(await s.moveCaptured(typed), isNull);
      await s.splitTransaction('t1', const [SplitPart('Ana', 50)]);
      expect(await s.moveCaptured('t1'), isNull);
      expect(s.transactions, hasLength(2));
    });

    test('a failed write changes nothing', () async {
      final db = _Failing(
        AppDb(NativeDatabase(File('${_dir.path}/d${_files++}.sqlite'))),
      );
      _open.add(db);
      final s = await _store(db);
      await _save(s, 't1');
      db.fail = true;
      expect(await s.moveCaptured('t1'), isNull);
      expect(s.transactions.single.id, 't1');
      expect(s.capturesOf('t1'), hasLength(1));
    });
  });

  group('upgrade', () {
    Future<File> v16({required bool keepTable}) async {
      final file = File('${_dir.path}/v16_$keepTable.sqlite');
      final fresh = _db(file);
      await fresh.upsertTransaction(_txn('t1'), rev: 4, by: 'a');
      await fresh.close();
      final raw = sqlite3.sqlite3.open(file.path);
      if (!keepTable) raw.execute('DROP TABLE captures');
      raw.execute('PRAGMA user_version = 16');
      raw.close();
      return file;
    }

    Future<void> verify(File file) async {
      final d = _db(file);
      final data = await d.loadDomain();
      expect(data.transactions.single.id, 't1');
      expect(data.captures, isEmpty);
      expect((await d.loadRecordMeta())['txn/t1']!.rev, 4);
      await d.saveCaptured(records: [_rec('r', txnId: 't1')]);
      expect((await d.loadDomain()).captures, [_rec('r', txnId: 't1')]);
      // Running the step again on an upgraded file is safe.
      await d.db.migration.onUpgrade(Migrator(d.db), 16, 17);
      expect((await d.loadDomain()).captures, hasLength(1));
      expect(AppDb.dbSchemaVersion, 17);
    }

    test('v16 to v17 keeps the rows', () async {
      await verify(await v16(keepTable: false));
    });

    test('an interrupted upgrade resumes', () async {
      await verify(await v16(keepTable: true));
    });
  });
}

// Actions on several selected entries: change, delete, add to a group, and
// their Undo. File-backed Drift and mocked prefs; made-up data only.
import 'dart:io';

import 'package:drift/native.dart';
import 'package:expense/data/app_db.dart';
import 'package:expense/data/domain_store.dart';
import 'package:expense/data/drift_domain_store.dart';
import 'package:expense/data/prefs_domain_store.dart';
import 'package:expense/entry_batch.dart';
import 'package:expense/models.dart';
import 'package:expense/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

late Directory _dir;
late _Failing _db;

/// Fails a batch after all of it went in.
class _Failing extends DriftDomainStore {
  _Failing(super.db);
  bool fail = false;

  @override
  Future<void> saveBatch({
    List<CapturedEntry> entries = const [],
    List<TombEntry> removed = const [],
    List<({String type, String id})> revived = const [],
    List<RevisedLoan> loans = const [],
    List<TombEntry> removedLoans = const [],
    List<RevisedRecord> meta = const [],
  }) => db.transaction(() async {
    await super.saveBatch(
      entries: entries,
      removed: removed,
      revived: revived,
      loans: loans,
      removedLoans: removedLoans,
      meta: meta,
    );
    if (fail) throw StateError('disk full');
  });
}

Txn _txn(
  String id, {
  double amount = 250,
  String type = 'expense',
  String categoryId = 'food',
  String note = '',
  String? merchant = 'Tea Shop',
  String? billId,
}) => Txn(
  id: id,
  type: type,
  amount: amount,
  categoryId: categoryId,
  date: DateTime(2026, 9, 1).millisecondsSinceEpoch,
  note: note,
  mode: 'bank',
  accountId: 'bank',
  projectId: '',
  merchant: merchant,
  billId: billId,
  billDue: billId == null ? null : '2026-09-01',
);

Future<ExpenseStore> _open(DomainStore backend) async {
  final s = ExpenseStore(domainOverride: backend);
  await s.load();
  s.deviceId = 'phone';
  return s;
}

/// Puts entries in as captured messages do, each with its record.
Future<void> _add(ExpenseStore s, List<Txn> entries) async {
  expect(
    await s.saveCaptured(
      entries: entries,
      records: [
        for (final t in entries)
          CaptureRecord(
            id: 'r-${t.id}',
            textKey: 'text-${t.id}',
            refKey: '',
            amount: t.amount,
            isIncome: !t.isExpense,
            date: t.date,
            txnId: t.id,
            status: 'added',
          ),
      ],
    ),
    isTrue,
  );
}

Map<String, Object> _entries(Iterable<Txn> list) => {
  for (final t in list) t.id: t.toJson(),
};

Map<String, Object> _loans(Iterable<Loan> list) => {
  for (final l in list) l.id: l.toJson(),
};

/// Everything a batch may touch, as text, in a fixed order.
String _picture(Iterable<Txn> txns, Iterable<Loan> loans) {
  final t = [for (final x in txns) '${x.toJson()}']..sort();
  final l = [for (final x in loans) '${x.toJson()}']..sort();
  return '$t\n$l';
}

Future<String> _disk(DomainStore d) async {
  final data = await d.loadDomain();
  final meta = await d.loadRecordMeta();
  final revs = [
    for (final e in meta.entries)
      if (e.key.startsWith('txn/') || e.key.startsWith('loan/'))
        '${e.key}:${e.value.rev}',
  ]..sort();
  final tombs = [
    for (final t in await d.loadTombstones()) '${t.key}:${t.rev}',
  ]..sort();
  return '${_picture(data.transactions, data.loans)}\n$revs\n$tombs';
}

Future<int Function()> _counter(ExpenseStore s) async {
  var n = 0;
  s.addListener(() => n++);
  return () => n;
}

/// e1 and e2 are plain, s1 is split with Ram and Sita.
Future<ExpenseStore> _seeded() async {
  final s = await _open(_db);
  await _add(s, [
    _txn('e1', note: 'Momo'),
    _txn('e2', billId: 'rent'),
    _txn('s1', amount: 900),
  ]);
  expect(
    await s.splitTransaction('s1', const [
      SplitPart('Ram', 300),
      SplitPart('Sita', 200),
    ]),
    isTrue,
  );
  await s.addRepayment(s.loans.first.id, 50, DateTime(2026, 9, 2), '');
  return s;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    _dir = await Directory.systemTemp.createTemp('batch_');
    _db = _Failing(AppDb(NativeDatabase(File('${_dir.path}/d.sqlite'))));
  });
  tearDown(() async {
    await _db.close();
    try {
      await _dir.delete(recursive: true);
    } catch (_) {}
  });

  group('changing one field', () {
    test('category, account and event change and undo, fields kept', () async {
      final s = await _seeded();
      final cat = await s.addCategory('Pets');
      final ledger = await s.addLedger('Shop');
      final project = await s.addProject('Trip', '');
      final original = _entries(s.transactions);

      for (final (field, key, value) in [
        (EntryField.category, 'categoryId', cat),
        (EntryField.ledger, 'ledgerId', ledger),
        (EntryField.project, 'projectId', project),
      ]) {
        final told = await _counter(s);
        final change = await s.changeEntries(
          ['e1', 'e2', 'e1', 'nobody'],
          categoryId: field == EntryField.category ? value : null,
          ledgerId: field == EntryField.ledger ? value : null,
          projectId: field == EntryField.project ? value : null,
        );
        expect(told(), 1);
        expect(change!.field, field);
        expect(change.oldValues.keys, unorderedEquals(['e1', 'e2']));

        final saved = _entries((await _open(_db)).transactions);
        for (final id in ['e1', 'e2']) {
          expect(saved[id], {...original[id] as Map, key: value});
        }
        expect(saved['s1'], original['s1']);

        expect(await s.undoEntryChange(change), isTrue);
        expect(told(), 2);
        expect(_entries((await _open(_db)).transactions), original);
      }
    });

    test('only entries that differ are named; bills told once', () async {
      final s = await _seeded();
      var bills = 0;
      s.onBillsChanged = () => bills++;
      final told = await _counter(s);
      final same = await s.changeEntries(['e1', 'e2'], categoryId: 'food');
      expect(same!.isEmpty, isTrue);
      expect(told(), 0);
      expect(bills, 0);
      await s.changeEntries(['e1', 'e2'], categoryId: 'other');
      expect(bills, 1);
    });

    test('mixed types and unknown targets change nothing', () async {
      final s = await _seeded();
      await _add(s, [_txn('in', type: 'income', categoryId: 'salary')]);
      final before = await _disk(_db);
      final told = await _counter(s);
      expect(await s.changeEntries(['e1', 'in'], categoryId: 'food'), isNull);
      expect(await s.changeEntries(['e1'], categoryId: 'nope'), isNull);
      expect(await s.changeEntries(['e1'], ledgerId: 'nope'), isNull);
      expect(await s.changeEntries(['e1'], projectId: 'nope'), isNull);
      expect(told(), 0);
      expect(await _disk(_db), before);
    });

    test('undo leaves a later edit and survives a deleted category', () async {
      final s = await _seeded();
      final a = await s.addCategory('A');
      final b = await s.addCategory('B');
      await s.changeEntries(['e2'], categoryId: a);
      final change = await s.changeEntries(['e1', 'e2'], categoryId: b);
      expect(await s.updateTransaction('e1', categoryId: 'other'), isTrue);
      expect(await s.deleteCategory(a), isTrue);

      expect(await s.undoEntryChange(change!), isTrue);
      final byId = {for (final t in s.transactions) t.id: t.categoryId};
      expect(byId['e1'], 'other');
      // Its old category is gone, so it keeps the new one.
      expect(byId['e2'], b);
    });
  });

  group('deleting', () {
    for (final deleteLoans in [true, false]) {
      test('${deleteLoans ? 'with' : 'keeping'} split loans, undone', () async {
        final s = await _seeded();
        final original = _picture(s.transactions, s.loans);
        final order = [for (final l in s.loans) l.id];
        var bills = 0, loanCalls = 0;
        s.onBillsChanged = () => bills++;
        s.onLoansChanged = () => loanCalls++;
        final told = await _counter(s);

        final gone = await s.deleteEntries([
          's1',
          'e2',
          's1',
          'nobody',
        ], deleteLoans: deleteLoans);
        expect([told(), bills, loanCalls], [1, 1, 1]);
        expect(gone!.entries.map((t) => t.id), unorderedEquals(['s1', 'e2']));
        var fresh = await _open(_db);
        expect(fresh.transactions.map((t) => t.id), ['e1']);
        expect(fresh.loans, hasLength(deleteLoans ? 0 : 2));
        expect(fresh.loans.every((l) => l.splitOf == null), isTrue);
        final tombs = {for (final t in await _db.loadTombstones()) t.key};
        expect(tombs, containsAll(['txn/s1', 'txn/e2']));
        expect(
          tombs.where((k) => k.startsWith('loan/')),
          hasLength(deleteLoans ? 2 : 0),
        );

        expect(await s.restoreEntries(gone), isTrue);
        expect([told(), bills, loanCalls], [2, 2, 2]);
        expect([for (final l in s.loans) l.id], order);
        fresh = await _open(_db);
        expect(_picture(fresh.transactions, fresh.loans), original);
        expect(await _db.loadTombstones(), isEmpty);

        // Again adds nothing twice.
        expect(await s.restoreEntries(gone), isTrue);
        expect(told(), 2);
        expect(_picture(s.transactions, s.loans), original);
      });
    }

    test('a restore outranks the delete in a later merge', () async {
      final s = await _seeded();
      final original = _picture(s.transactions, s.loans);
      final gone = await s.deleteEntries(['e1', 's1'], deleteLoans: true);
      final deleted = s.exportSnapshotV2();
      await s.restoreEntries(gone!);
      await s.importSnapshotV2(deleted);
      final fresh = await _open(_db);
      expect(_picture(fresh.transactions, fresh.loans), original);
    });

    test('a deleted captured entry stays deleted on a rescan', () async {
      final s = await _seeded();
      await s.deleteEntries(['e1'], deleteLoans: false);
      final fresh = await _open(_db);
      final record = fresh.captures.firstWhere((r) => r.id == 'r-e1');
      expect(record.txnId, 'e1');
      await fresh.saveCaptured(
        entries: [_txn('again')],
        records: [record.copyWith(txnId: 'again')],
      );
      expect(fresh.transactions.any((t) => t.id == 'again'), isFalse);
    });

    test('5,000 entries delete and come back', () async {
      final s = await _open(_db);
      await _add(s, [for (var i = 0; i < 5000; i++) _txn('n$i')]);
      final ids = [for (final t in s.transactions) t.id];
      final gone = await s.deleteEntries(ids, deleteLoans: true);
      expect(s.transactions, isEmpty);
      expect(await s.restoreEntries(gone!), isTrue);
      expect((await _db.loadDomain()).transactions, hasLength(5000));
    });
  });

  test('a failed write changes neither memory nor disk', () async {
    final s = await _seeded();
    Future<void> unchanged(Future<Object?> Function() act, Object? result) async {
      final disk = await _disk(_db);
      final memory = _picture(s.transactions, s.loans);
      final revisions = s.revisionCount;
      final told = await _counter(s);
      _db.fail = true;
      expect(await act(), result);
      _db.fail = false;
      expect(told(), 1);
      expect(_picture(s.transactions, s.loans), memory);
      expect(s.revisionCount, revisions);
      expect(await _disk(_db), disk);
    }

    await unchanged(
      () => s.changeEntries(['e1', 'e2'], categoryId: 'other'),
      null,
    );
    await unchanged(
      () => s.deleteEntries(['e1', 's1'], deleteLoans: true),
      null,
    );
    await unchanged(
      () => s.deleteEntries(['e1', 's1'], deleteLoans: false),
      null,
    );
    final gone = await s.deleteEntries(['e1', 's1'], deleteLoans: true);
    await unchanged(() => s.restoreEntries(gone!), false);
    expect(await s.restoreEntries(gone!), isTrue);
  });

  group('adding to a group', () {
    test('copies expenses once, skips the rest, undoes', () async {
      final s = await _seeded();
      await _add(s, [
        _txn('h', amount: 100, note: ' ', merchant: 'Cafe'),
        _txn('c', merchant: null),
        _txn('in', type: 'income', categoryId: 'salary'),
      ]);
      final flat = await s.addGroup('Flat', memberNames: ['Sita', 'Hari']);
      final trip = await s.addGroup('Trip');
      await s.addGroupExpense(
        groupId: flat,
        title: 'Gas',
        total: 30,
        paidByMemberId: kYouMemberId,
        splitMethod: kSplitEqual,
        shares: const [],
      );
      final money = _picture(s.transactions, s.loans);
      final lent = s.pendingLoansTotal;
      final told = await _counter(s);

      final add = await s.addEntriesToGroup(flat, [
        'e1',
        'h',
        'c',
        'e1',
        's1',
        'in',
        'nobody',
      ]);
      expect(told(), 1);
      expect(add!.expenseIds, ['entry-e1', 'entry-h', 'entry-c']);
      expect([add.alreadyInGroup, add.split, add.income], [0, 1, 1]);

      var saved = (await _open(_db)).groups.firstWhere((g) => g.id == flat);
      final copy = {for (final e in saved.expenses) e.id: e};
      expect(copy['entry-e1']!.title, 'Momo');
      expect(copy['entry-h']!.title, 'Cafe');
      expect(copy['entry-c']!.title, contains('Food'));
      final h = copy['entry-h']!;
      expect(h.total, 100);
      expect(h.categoryId, 'food');
      expect(h.paidByMemberId, kYouMemberId);
      expect(h.splitMethod, kSplitEqual);
      expect(h.createdAt, DateTime(2026, 9, 1).millisecondsSinceEpoch);
      expect(h.shares.map((x) => x.amount), [33.34, 33.33, 33.33]);
      expect(h.shares.fold<int>(0, (n, x) => n + (x.amount * 100).round()), 10000);
      expect(h.shares.map((x) => x.id).toSet(), hasLength(3));
      expect(_picture(s.transactions, s.loans), money);
      expect(s.pendingLoansTotal, lent);

      final second = await s.addEntriesToGroup(trip, ['e1', 'h']);
      expect(second!.expenseIds, isEmpty);
      expect(second.alreadyInGroup, 2);
      expect(await s.addEntriesToGroup('nope', ['e2']), isNull);
      expect(told(), 1);

      expect(await s.undoGroupAdd(add), isTrue);
      expect(told(), 2);
      saved = (await _open(_db)).groups.firstWhere((g) => g.id == flat);
      expect(saved.expenses.single.title, 'Gas');
      expect(_picture(s.transactions, s.loans), money);
    });
  });

  test('the prefs store changes, deletes and restores', () async {
    final prefs = await SharedPreferences.getInstance();
    final backend = PrefsDomainStore(prefs);
    final s = await _open(backend);
    await _add(s, [_txn('e1'), _txn('s1', amount: 900)]);
    await s.splitTransaction('s1', const [SplitPart('Ram', 300)]);
    await s.addRepayment(s.loans.single.id, 50, DateTime(2026, 9, 2), '');

    await s.changeEntries(['e1'], categoryId: 'other');
    var fresh = await _open(backend);
    expect(
      fresh.transactions.firstWhere((t) => t.id == 'e1').categoryId,
      'other',
    );

    final original = _picture(s.transactions, s.loans);
    final gone = await s.deleteEntries(['e1', 's1'], deleteLoans: true);
    fresh = await _open(backend);
    expect(fresh.transactions, isEmpty);
    expect(fresh.loans, isEmpty);
    expect(await backend.loadTombstones(), hasLength(3));

    expect(await s.restoreEntries(gone!), isTrue);
    fresh = await _open(backend);
    expect(_picture(fresh.transactions, fresh.loans), original);
    expect(_loans(fresh.loans), _loans(s.loans));
    expect(await backend.loadTombstones(), isEmpty);
  });
}

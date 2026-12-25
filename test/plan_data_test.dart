// Plan round 2 data: monthly limits, the new bill fields, goals, safe to spend
// in both modes, a bill's icon and the upgrades from v14 and v15. Real
// file-backed Drift databases and mocked prefs.
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Migrator;
import 'package:drift/native.dart';
import 'package:expense/calendar/period.dart';
import 'package:expense/data/app_db.dart';
import 'package:expense/data/domain_store.dart';
import 'package:expense/data/drift_domain_store.dart';
import 'package:expense/models.dart';
import 'package:expense/plan_math.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/sync_v2.dart';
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

Future<ExpenseStore> _store(DomainStore? backend, String device) async {
  SharedPreferences.setMockInitialValues({});
  final s = ExpenseStore(domainOverride: backend);
  await s.load();
  s.deviceId = device;
  return s;
}

Future<String> _fullBill(ExpenseStore s, {String? ledgerId}) async =>
    (await s.addBill(
      name: 'Electricity',
      amount: 900,
      categoryId: 'bills',
      anchor: '2026-09-15',
      ledgerId: ledgerId,
      note: 'meter 4',
      every: 2,
      endDate: '2027-09-15',
      endCount: 6,
      iconType: 'icon',
      iconValue: 'bolt',
    ))!;

/// A goal with 400 in and 100 out.
Future<String> _goal(ExpenseStore s, {String? ledgerId}) async {
  final id = (await s.addGoal(
    name: 'Trip',
    target: 1000,
    targetDate: '2026-12-15',
    ledgerId: ledgerId,
  ))!;
  await s.addGoalMove(id, 400, date: DateTime(2026, 9, 1));
  await s.addGoalMove(id, -100, date: DateTime(2026, 9, 2), note: 'back');
  return id;
}

/// Takes a bills table back to what it was before [columns] existed.
void _rewind(File file, int version, List<String> columns) {
  final raw = sqlite3.sqlite3.open(file.path);
  for (final column in columns) {
    raw.execute('ALTER TABLE bills DROP COLUMN "$column"');
  }
  raw.execute('PRAGMA user_version = $version');
  raw.close();
}

const _iconColumns = ['icon_type', 'icon_value'];

void main() {
  setUp(() async => _dir = await Directory.systemTemp.createTemp('plan_'));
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

  group('cycles', () {
    Bill bill({
      String repeat = 'month',
      int every = 1,
      String anchor = '2026-01-31',
      String? endDate,
      int? endCount,
      List<String> skips = const [],
    }) => Bill(
      id: 'b',
      name: 'N',
      amount: 1,
      categoryId: 'c',
      anchor: anchor,
      repeat: repeat,
      every: every,
      endDate: endDate,
      endCount: endCount,
      skips: skips,
    );
    List<String> dates(Bill b) => [
      for (final d in billOccurrences(b, DateTime(2026), DateTime(2027)))
        isoDay(d),
    ];

    test('every N months and weeks', () {
      expect(dates(bill(every: 3)), [
        '2026-01-31',
        '2026-04-30',
        '2026-07-31',
        '2026-10-31',
      ]);
      final fortnight = bill(
        repeat: 'week',
        every: 2,
        anchor: '2026-01-05',
        endCount: 3,
      );
      expect(dates(fortnight), ['2026-01-05', '2026-01-19', '2026-02-02']);
      expect(
        billCycleKey(fortnight, DateTime(2026, 1, 18)),
        billCycleKey(fortnight, DateTime(2026, 1, 5)),
      );
    });

    test('a bill past its end has nothing due', () {
      expect(dates(bill(endDate: '2026-03-30')), ['2026-01-31', '2026-02-28']);
      final two = bill(endCount: 2, skips: const ['2026-01-31']);
      final today = DateTime(2026, 2, 1);
      expect(nextOpenDue(two, const [], today: today), DateTime(2026, 2, 28));
      final done = two.copyWith(skips: ['2026-01-31', '2026-02-28']);
      expect(isBillFinished(done, const [], today: today), isTrue);
      expect(billHistory(done, const []).map((e) => e.skipped), [true, true]);
    });
  });

  test('a different amount paid becomes the bill amount', () async {
    final s = await _store(null, 'a');
    final id = await _fullBill(s);
    await s.payBill(
      id,
      DateTime(2026, 9, 15),
      amount: 1234.5,
      date: DateTime(2026, 9, 14),
    );
    expect(s.bills.single.amount, 1234.5);
    // The next payment starts from it, and leaves it as it is.
    await s.payBill(id, DateTime(2026, 11, 15), date: DateTime(2026, 11, 15));
    expect(s.transactions.map((t) => t.amount), everyElement(1234.5));
    expect(s.bills.single.amount, 1234.5);
    await s.deleteTransaction(
      s.transactions.firstWhere((t) => t.billDue == '2026-11-15').id,
    );
    final history = s.billHistoryOf(id);
    expect(history.single.payment!.amount, 1234.5);
    expect(history.single.skipped, isFalse);
  });

  test('budgets and limits per account leave the selection alone', () async {
    final s = await _store(_db(), 'a');
    final shop = await s.addLedger('Shop');
    await s.setBudget('food', 700, ledgerId: shop);
    await s.setMonthlyLimit(2000, ledgerId: shop);
    expect(s.currentLedgerId, kPersonalLedgerId);
    expect(s.budgetsIn(shop), {'food': 700});
    expect(s.budgetsIn(kPersonalLedgerId), isEmpty);
    expect(s.monthlyLimitOf(shop), 2000);
    expect(s.monthlyLimitOf(kPersonalLedgerId), 0);
    final saved = await _open.single.loadDomain();
    expect(saved.ledgers.firstWhere((l) => l.id == shop).monthlyLimit, 2000);
    await s.setBudget('food', 0, ledgerId: shop);
    await s.setMonthlyLimit(0, ledgerId: shop);
    expect(s.budgetsIn(shop), isEmpty);
    expect(s.monthlyLimitOf(shop), 0);
  });

  test('safe to spend with and without a monthly limit', () async {
    final s = await _store(null, 'a');
    final today = DateTime(2026, 9, 10);
    final period = const GregorianCalendarSystem().periodOf(today);
    SafeToSpend of([String? ledgerId]) =>
        s.safeToSpend(period: period, today: today, ledgerId: ledgerId);
    Future<void> spend(double amount, String category, {String? ledgerId}) =>
        s.addTransaction(
          type: 'expense',
          amount: amount,
          categoryId: category,
          date: today,
          ledgerId: ledgerId,
        );
    Future<void> due(double amount, String category) => s.addBill(
      name: category,
      amount: amount,
      categoryId: category,
      anchor: '2026-09-15',
    );

    await spend(100, 'food');
    await spend(50, 'bills');
    await due(200, 'food');
    await due(300, 'bills');
    expect(of().hasPlan, isFalse);

    await s.setBudget('food', 1000);
    var r = of();
    expect(
      (r.plan, r.spent, r.reserved, r.everydayToday, r.left),
      (1000, 100, 200, 100, 700),
    );

    await s.setMonthlyLimit(5000);
    r = of();
    expect(
      (r.plan, r.spent, r.reserved, r.everydayToday, r.left),
      (5000, 150, 500, 150, 4350),
    );

    final shop = await s.addLedger('Shop');
    await s.setMonthlyLimit(400, ledgerId: shop);
    await spend(40, 'food', ledgerId: shop);
    expect(of(shop).left, 360);
    await s.selectAllAccounts();
    expect((of().plan, of().left), (5400, 4710));
  });

  test('goal maths', () async {
    final s = await _store(null, 'a');
    final id = await _goal(s);
    expect(s.goalSavedOf(id), 300);
    expect(await s.addGoalMove(id, -300.01), isNull);
    expect(await s.addGoalMove(id, 0), isNull);
    final deposit = s.movesOf(id).last;
    expect(deposit.amount, 400);
    expect(await s.deleteGoalMove(deposit.id), isFalse);
    final out = s.movesOf(id).first;
    expect(await s.deleteGoalMove(out.id), isTrue);
    expect(s.goalSavedOf(id), 400);
    expect(await s.restoreGoalMove(out), isTrue);
    expect(s.goalSavedOf(id), 300);
    expect(
      s.goalMonthlyNeededOf(id, today: DateTime(2026, 9, 10)),
      233.34, // 700 over 3 months, rounded up
    );
    expect(s.goalMonthlyNeededOf(id, today: DateTime(2027, 2, 1)), 700);
    expect(s.transactions, isEmpty);
    expect(goalSaved('g', const [
      GoalMove(id: 'm', goalId: 'g', amount: -5, date: 0),
    ]), 0);
  });

  test('goal delete, undo and account deletion', () async {
    final s = await _store(_db(), 'a');
    final shop = await s.addLedger('Shop');
    final book = s.ledgerOf(shop);
    final id = await _goal(s, ledgerId: shop);
    final goal = s.goals.single;
    final moves = s.movesOf(id);

    await s.deleteGoal(id);
    expect(s.goals, isEmpty);
    expect(s.goalMoves, isEmpty);
    expect((await _open.single.loadDomain()).goalMoves, isEmpty);
    expect(s.tombstoneEntries, contains('goal/$id'));
    await s.restoreGoal(goal, index: 0, moves: moves);
    expect(s.goalSavedOf(id), 300);
    expect(s.tombstoneEntries, isNot(contains('goal/$id')));

    await s.deleteLedger(shop);
    expect(s.goals.single.ledgerId, kPersonalLedgerId);
    await s.restoreLedger(
      book,
      index: 2,
      mergedBudgetKeys: {},
      entryIds: {},
      loanIds: {},
      goalIds: {id},
      wasCurrent: false,
    );
    expect(s.goals.single.ledgerId, shop);
    expect((await _open.single.loadDomain()).goals.single.ledgerId, shop);

    await s.eraseAll();
    expect(s.goals, isEmpty);
    expect(s.goalMoves, isEmpty);
    final saved = await _open.single.loadDomain();
    expect(saved.goals, isEmpty);
    expect(saved.goalMoves, isEmpty);
  });

  test('prefs keeps limits, bill fields and goals', () async {
    final a = await _store(null, 'a');
    await a.setMonthlyLimit(2500);
    await _fullBill(a);
    await _goal(a);
    final b = ExpenseStore();
    await b.load();
    expect(b.monthlyLimitOf(kPersonalLedgerId), 2500);
    expect(b.bills, a.bills);
    expect(b.goals, a.goals);
    expect(b.goalMoves, a.goalMoves);
  });

  test('drift and backup round-trip', () async {
    final a = await _store(_db(), 'a');
    final empty = jsonDecode(a.exportJson()) as Map<String, dynamic>;
    expect(empty.containsKey('goals'), isFalse);
    expect(empty.containsKey('goalMoves'), isFalse);
    await a.setMonthlyLimit(2500);
    await _fullBill(a);
    await _goal(a);
    final saved = await _open.single.loadDomain();
    expect(saved.bills, a.bills);
    expect(saved.goals, a.goals);
    expect(saved.goalMoves.toSet(), a.goalMoves.toSet());

    final b = await _store(_db(), 'b');
    await b.importSnapshotString(a.exportJson(), force: true);
    expect(b.monthlyLimitOf(kPersonalLedgerId), 2500);
    expect(b.bills, a.bills);
    expect(b.goals, a.goals);
    expect(b.goalMoves.toSet(), a.goalMoves.toSet());

    final c = await _store(_db(), 'c');
    await c.importFilePayload(a.exportJson());
    expect(c.monthlyLimitOf(kPersonalLedgerId), 2500);
    expect(c.goals, a.goals);
    expect(c.goalMoves.toSet(), a.goalMoves.toSet());
  });

  test('sync carries goals and their deletion', () async {
    final a = await _store(_db(), 'a');
    final b = await _store(_db(), 'b');
    await a.setMonthlyLimit(2500);
    await _fullBill(a);
    final id = await _goal(a);
    await b.importSnapshotV2(a.exportSnapshotV2());
    expect(b.monthlyLimitOf(kPersonalLedgerId), 2500);
    expect(b.bills, a.bills);
    expect(b.goals, a.goals);
    expect(b.goalSavedOf(id), 300);
    expect(a.v2RecordsFor(['goal/$id']).single.data, a.goals.single.toJson());

    await a.deleteGoal(id);
    await b.importSnapshotV2(a.exportSnapshotV2());
    expect(b.goals, isEmpty);
    expect(b.goalMoves, isEmpty);
    expect((await _open.last.loadDomain()).goalMoves, isEmpty);
  });

  test('a record without the new keys keeps the values here', () async {
    final a = await _store(_db(), 'a');
    await a.setMonthlyLimit(2500);
    await _fullBill(a);
    final bill = a.bills.single;
    final json = jsonDecode(a.exportSnapshotV2()) as Map<String, dynamic>;
    for (final r in (json['records'] as List).cast<Map<String, dynamic>>()) {
      final data = r['d'];
      if (data is! Map) continue;
      if (r['t'] == SyncType.bill) {
        for (final key in const [
          'note', 'every', 'endDate', 'endCount', 'iconType', 'iconValue', //
        ]) {
          data.remove(key);
        }
        data['name'] = 'Renamed';
      } else if (r['t'] == SyncType.ledger && r['id'] == kPersonalLedgerId) {
        data.remove('monthlyLimit');
        data['name'] = 'Mine';
      } else {
        continue;
      }
      r['rev'] = (r['rev'] as int) + 1;
      r['by'] = 'old';
    }
    await a.importSnapshotV2(jsonEncode(json));
    expect(a.bills.single, bill.copyWith(name: 'Renamed'));
    expect(a.ledgerOf(kPersonalLedgerId).name, 'Mine');
    expect(a.monthlyLimitOf(kPersonalLedgerId), 2500);
  });

  test('a bill icon or emoji travels, and so does going back', () async {
    final a = await _store(_db(), 'a');
    final b = await _store(_db(), 'b');
    Future<String> add(String name, String type, String value) async =>
        (await a.addBill(
          name: name,
          amount: 100,
          categoryId: 'bills',
          anchor: '2026-09-15',
          iconType: type,
          iconValue: value,
        ))!;
    final net = await add('Internet', 'icon', 'wifi');
    final tv = await add('TV', 'emoji', ' 📺🔥 ');
    final plain = await add('Rent', 'icon', '');
    expect((a.billById(tv)!.iconType, a.billById(tv)!.iconValue), (
      'emoji',
      '📺',
    ));
    expect((a.billById(plain)!.iconType, a.billById(plain)!.iconValue), (
      '',
      '',
    ));
    expect((await _open.first.loadDomain()).bills, a.bills);

    await b.importSnapshotV2(a.exportSnapshotV2());
    expect(b.bills.toSet(), a.bills.toSet());
    final c = await _store(_db(), 'c');
    await c.importSnapshotString(a.exportJson(), force: true);
    expect(c.bills, a.bills);
    final d = await _store(null, 'd');
    await d.importFilePayload(a.exportJson());
    expect(d.bills.toSet(), a.bills.toSet());

    await a.updateBill(a.billById(net)!.copyWith(iconType: '', iconValue: ''));
    await b.importSnapshotV2(a.exportSnapshotV2());
    expect(b.billById(net)!.iconValue, '');
    expect(b.billById(tv)!.iconValue, '📺');
  });

  test('the v15 database without the icon columns upgrades', () async {
    final file = File('${_dir.path}/v15.sqlite');
    final fresh = _db(file);
    const bill = Bill(
      id: 'b',
      name: 'N',
      amount: 1,
      categoryId: 'c',
      anchor: '2026-01-01',
      note: 'kept',
      every: 2,
    );
    await fresh.upsertBill(bill, rev: 4, by: 'a');
    await fresh.close();
    _rewind(file, 15, _iconColumns);

    final d = _db(file);
    expect((await d.loadDomain()).bills, [bill]);
    expect((await d.loadRecordMeta())['bill/b']!.rev, 4);
    final next = bill.copyWith(iconType: 'emoji', iconValue: '💧');
    await d.upsertBill(next, rev: 5, by: 'a');
    expect((await d.loadDomain()).bills, [next]);
    // Running the step again on an upgraded file is safe.
    await d.db.migration.onUpgrade(Migrator(d.db), 15, 16);
    expect((await d.loadDomain()).bills, [next]);
  });

  test('a v15 database with the dropped bill columns keeps working', () async {
    final file = File('${_dir.path}/x.sqlite');
    final fresh = _db(file);
    const bill = Bill(
      id: 'b',
      name: 'N',
      amount: 1,
      categoryId: 'c',
      anchor: '2026-01-01',
    );
    await fresh.upsertBill(bill, rev: 1, by: 'a');
    await fresh.close();
    // As an earlier development build of v15 made them.
    final raw = sqlite3.sqlite3.open(file.path);
    for (final column in const [
      'varies INTEGER NOT NULL DEFAULT 0',
      "kind TEXT NOT NULL DEFAULT ''",
      "details TEXT NOT NULL DEFAULT ''",
      "pay_app TEXT NOT NULL DEFAULT ''",
    ]) {
      raw.execute('ALTER TABLE bills ADD COLUMN $column');
    }
    raw.execute("UPDATE bills SET varies = 1, kind = 'water'");
    raw.close();
    _rewind(file, 15, _iconColumns);

    final d = _db(file);
    expect((await d.loadDomain()).bills, [bill]);
    await d.upsertBill(bill.copyWith(amount: 2), rev: 2, by: 'a');
    const added = Bill(
      id: 'b2',
      name: 'M',
      amount: 3,
      categoryId: 'c',
      anchor: '2026-01-01',
    );
    await d.upsertBill(added, rev: 1, by: 'a');
    expect(
      (await d.loadDomain()).bills,
      unorderedEquals([bill.copyWith(amount: 2), added]),
    );
  });

  test('a v14 database upgrades', () async {
    final file = File('${_dir.path}/m.sqlite');
    final fresh = _db(file);
    await fresh.replaceAll(
      const DomainData(
        categories: [Category(id: 'c', name: 'C', icon: 0, color: 0)],
        transactions: [],
        loans: [],
        projects: [],
        ledgers: [Ledger(id: kPersonalLedgerId, name: 'Personal')],
        bills: [
          Bill(
            id: 'b',
            name: 'N',
            amount: 1,
            categoryId: 'c',
            anchor: '2026-01-01',
          ),
        ],
      ),
    );
    await fresh.close();
    _rewind(file, 14, const [
      'note', 'every', 'end_date', 'end_count', ..._iconColumns, //
    ]);
    final raw = sqlite3.sqlite3.open(file.path);
    raw.execute('ALTER TABLE ledgers DROP COLUMN monthly_limit');
    raw.execute('DROP TABLE goals');
    raw.execute('DROP TABLE goal_moves');
    raw.execute('PRAGMA user_version = 14');
    raw.close();

    final d = _db(file);
    final data = await d.loadDomain();
    expect(data.bills.single.name, 'N');
    expect(data.bills.single.every, 1);
    expect(data.bills.single.endDate, isNull);
    expect((data.bills.single.iconType, data.bills.single.iconValue), ('', ''));
    expect(data.ledgers.map((l) => l.monthlyLimit).toSet(), {0});
    expect(data.goals, isEmpty);
    await d.upsertGoal(
      const Goal(id: 'g', name: 'G', target: 5),
      rev: 2,
      by: 'z',
    );
    expect((await d.loadRecordMeta())['goal/g']!.rev, 2);
  });
}

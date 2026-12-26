// Bills in the store: writes, payments, dependents, backup, sync, LAN and the
// v13 -> v14 upgrade. Real file-backed Drift databases and mocked prefs.
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Migrator;
import 'package:drift/native.dart';
import 'package:expense/data/app_db.dart';
import 'package:expense/data/domain_store.dart';
import 'package:expense/data/drift_domain_store.dart';
import 'package:expense/data/prefs_domain_store.dart';
import 'package:expense/models.dart';
import 'package:expense/plan_math.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/lan_store_adapter.dart';
import 'package:expense/sync/sync_v2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite3;

final _due = DateTime(2026, 9, 15);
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

Future<String> _add(
  ExpenseStore s, {
  String categoryId = 'bills',
  String mode = 'bank',
  String accountId = 'acct_bank',
  String? ledgerId,
}) async => (await s.addBill(
  name: 'Internet',
  amount: 1500,
  categoryId: categoryId,
  anchor: '2026-09-15',
  mode: mode,
  accountId: accountId,
  ledgerId: ledgerId,
))!;

bool _paid(ExpenseStore s) =>
    isBillPaid(s.bills.single, _due, s.transactions);

void main() {
  setUp(() async => _dir = await Directory.systemTemp.createTemp('bills_'));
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

  test('add, edit, skip and reload from the database', () async {
    final file = File('${_dir.path}/r.sqlite');
    final s = await _store(_db(file), 'a');
    var changes = 0;
    s.onBillsChanged = () => changes++;
    final id = await _add(s);
    expect(await s.updateBill(s.bills.single.copyWith(amount: 1600)), isTrue);
    await s.skipBill(id, _due);
    expect(isBillSkipped(s.bills.single, _due), isTrue);
    await s.unskipBill(id, _due);
    await s.skipBill(id, DateTime(2026, 10, 15));
    expect(changes, 5);
    final before = s.bills.single;
    await _open.last.close();

    final again = ExpenseStore(domainOverride: _db(file));
    await again.load();
    expect(again.bills.single, before);
    expect(again.recordRevisions['bill/$id']!.rev, 5);
  });

  test('the prefs backend keeps bills across loads', () async {
    final s = await _store(null, 'a');
    await _add(s);
    await s.payBill(s.bills.single.id, _due);
    final again = ExpenseStore();
    await again.load();
    expect(again.bills.single.name, 'Internet');
    expect(again.transactions.single.billDue, '2026-09-15');
  });

  test('payBill, delete and Undo', () async {
    final s = await _store(_db(), 'a');
    var changes = 0;
    final id = await _add(s);
    s.onBillsChanged = () => changes++;
    final txnId = await s.payBill(id, _due, date: DateTime(2026, 9, 14));
    final t = s.transactions.single;
    expect(t.id, txnId);
    expect(
      [t.type, t.amount, t.categoryId, t.mode, t.accountId, t.note, t.ledgerId],
      [
        'expense',
        1500,
        'bills',
        'bank',
        'acct_bank',
        'Internet',
        kPersonalLedgerId,
      ],
    );
    expect(_paid(s), isTrue);
    expect(await s.payBill(id, _due), isNull);
    expect(s.transactions, hasLength(1));

    await s.deleteTransaction(txnId!);
    expect(_paid(s), isFalse);
    await s.restoreTransaction(t);
    expect(_paid(s), isTrue);
    expect(changes, 3);
  });

  test('every way of editing an entry keeps billId and billDue', () async {
    final s = await _store(_db(), 'a');
    final id = await _add(s);
    final txnId = (await s.payBill(id, _due))!;
    void check() {
      expect(s.transactions.single.billId, id);
      expect(s.transactions.single.billDue, '2026-09-15');
    }

    await s.updateTransaction(txnId, amount: 1400, note: 'x');
    check();
    await s.setEntryAccount(txnId, 'acct_card');
    check();
    await s.mergeAccount('acct_card', 'acct_cash');
    check();
    await s.deleteCategory('bills');
    check();
    final book = await s.addLedger('Shop');
    await s.updateTransaction(txnId, ledgerId: book);
    await s.deleteLedger(book);
    check();
    final data = await _open.first.loadDomain();
    expect(data.transactions.single.billId, id);
  });

  test('deleting a bill keeps its entries and Undo outranks it', () async {
    final s = await _store(_db(), 'a');
    final id = await _add(s);
    await s.payBill(id, _due);
    final bill = s.bills.single;
    await s.deleteBill(id);
    expect(s.bills, isEmpty);
    expect(s.transactions, hasLength(1));
    final tomb = s.tombstoneEntries['bill/$id']!;
    await s.restoreBill(bill, index: 0);
    expect(s.bills.single, bill);
    expect(s.tombstoneEntries, isNot(contains('bill/$id')));
    expect(s.recordRevisions['bill/$id']!.rev, greaterThan(tomb.rev));
  });

  test('category, payment method and book deletes move bills', () async {
    final s = await _store(_db(), 'a');
    final bookId = await s.addLedger('Shop');
    final book = s.ledgerOf(bookId);
    final id = await _add(s, ledgerId: bookId);
    expect(await s.deleteAccount('acct_bank'), isFalse);
    await s.mergeAccount('acct_bank', 'acct_card');
    expect(s.bills.single.accountId, 'acct_card');
    expect(s.bills.single.mode, 'card');

    final category = s.categories.firstWhere((c) => c.id == 'bills');
    final at = s.categories.indexOf(category);
    await s.deleteCategory('bills');
    expect(s.bills.single.categoryId, 'other');
    await s.restoreCategory(
      category,
      index: at,
      entryIds: {},
      billIds: {id},
    );
    expect(s.bills.single.categoryId, 'bills');

    await s.deleteLedger(book.id);
    expect(s.bills.single.ledgerId, kPersonalLedgerId);
    await s.restoreLedger(
      book,
      index: 2,
      mergedBudgetKeys: {},
      entryIds: {},
      loanIds: {},
      billIds: {id},
      wasCurrent: false,
    );
    expect(s.bills.single.ledgerId, book.id);
    expect(s.ledgerBills, isEmpty);
    await s.selectAllAccounts();
    expect(s.ledgerBills, hasLength(1));
  });

  test('a finished one-off bill does not hold its payment method', () async {
    final s = await _store(null, 'A');
    await s.addBill(
      name: 'Old',
      amount: 10,
      categoryId: 'bills',
      anchor: '2020-01-05',
      repeat: 'once',
      mode: 'bank',
      accountId: 'acct_bank',
    );
    expect(s.accountPaysBill('acct_bank'), isFalse);
    expect(await s.deleteAccount('acct_bank'), isTrue);
  });

  test('erase all clears bills', () async {
    final s = await _store(_db(), 'a');
    await _add(s);
    await s.eraseAll();
    expect(s.bills, isEmpty);
    expect((await _open.first.loadDomain()).bills, isEmpty);
  });

  group('backup', () {
    test('bills and links round-trip, only written when present', () async {
      final a = await _store(_db(), 'a');
      final empty = jsonDecode(a.exportJson()) as Map<String, dynamic>;
      expect(empty.containsKey('bills'), isFalse);
      expect(empty['version'], 2);
      final id = await _add(a);
      await a.payBill(id, _due);
      final raw = a.exportJson();

      final b = await _store(_db(), 'b');
      expect(
        await b.importSnapshotString(raw, force: true),
        startsWith('Synced'),
      );
      expect(b.bills, a.bills);
      expect(_paid(b), isTrue);
      expect((await _open.last.loadDomain()).bills, a.bills);

      final c = await _store(_db(), 'c');
      await c.importFilePayload(raw);
      expect(c.bills, a.bills);
      expect(_paid(c), isTrue);
    });

    test('a file without the key leaves bills alone', () async {
      final old = (await _store(_db(), 'old')).exportJson();
      final s = await _store(_db(), 'a');
      await _add(s);
      await s.importSnapshotString(old, force: true);
      expect(s.bills, hasLength(1));
      expect((await _open.last.loadDomain()).bills, hasLength(1));
    });

    test('unknown keys are ignored', () async {
      final a = await _store(_db(), 'a');
      final id = await _add(a);
      await a.payBill(id, _due);
      final json = jsonDecode(a.exportJson()) as Map<String, dynamic>;
      json['goals'] = [1];
      (json['bills'] as List).first['colour'] = 'red';
      (json['transactions'] as List).first['future'] = true;
      final snap = Snapshot.decode(jsonEncode(json));
      expect(snap.bills, a.bills);
      expect(snap.transactions.single.billId, id);
    });
  });

  group('sync', () {
    test('bills merge, tombstones converge, payments travel', () async {
      final a = await _store(_db(), 'a');
      final b = await _store(_db(), 'b');
      var changes = 0;
      b.onBillsChanged = () => changes++;
      final id = await _add(a);
      await a.payBill(id, _due);
      await b.importSnapshotV2(a.exportSnapshotV2());
      expect(b.bills, a.bills);
      expect(_paid(b), isTrue);
      expect(changes, 1);
      expect(a.v2RecordsFor(['bill/$id']).single.data, a.bills.single.toJson());

      await b.updateBill(b.bills.single.copyWith(amount: 1700));
      await a.importSnapshotV2(b.exportSnapshotV2());
      expect(a.bills.single.amount, 1700);

      await a.deleteBill(id);
      await b.importSnapshotV2(a.exportSnapshotV2());
      expect(b.bills, isEmpty);
      expect(b.transactions, hasLength(1));
      await a.importSnapshotV2(b.exportSnapshotV2());
      expect(a.bills, isEmpty);
    });

    test('an unknown record type is skipped', () async {
      final a = await _store(_db(), 'a');
      await _add(a);
      final json = jsonDecode(a.exportSnapshotV2()) as Map<String, dynamic>;
      (json['records'] as List).add({
        't': 'goal',
        'id': 'g',
        'rev': 1,
        'by': 'z',
        'd': {'id': 'g'},
      });
      final b = await _store(_db(), 'b');
      await b.importSnapshotV2(jsonEncode(json));
      expect(b.bills, hasLength(1));
      expect(V2Snapshot.tryDecode(jsonEncode(json))!.records, isNotEmpty);
    });

    test('LAN sends bills and a web edit keeps the paid link', () async {
      final s = await _store(_db(), 'phone');
      final lan = ExpenseLanDataStore(s);
      lan.markAllSent();
      final id = await _add(s);
      expect(lan.takeChangedRows().where((r) => r['t'] == 'bill'), hasLength(1));
      final txnId = (await s.payBill(id, _due))!;
      expect(lan.rows().where((r) => r['t'] == 'bill'), hasLength(1));

      // What webapp/js/write.js txnData sends: no billId or billDue.
      final data = s.transactions.single.toJson()
        ..remove('billId')
        ..remove('billDue')
        ..['note'] = 'edited on the computer';
      await lan.applyRows([
        {
          't': 'txn',
          'id': txnId,
          'ua': DateTime.now().millisecondsSinceEpoch,
          'device_id': 'web',
          'd': 0,
          'data': data,
        },
      ]);
      expect(s.transactions.single.note, 'edited on the computer');
      expect(_paid(s), isTrue);

      final bill = lan.rows().firstWhere((r) => r['t'] == 'bill');
      await lan.applyRows([
        {...bill, 'ua': (bill['ua'] as int) + 1, 'd': 1},
      ]);
      expect(s.bills, isEmpty);
    });
  });

  group('migration', () {
    Future<File> v13(List<String> extra) async {
      final file = File('${_dir.path}/m.sqlite');
      final fresh = _db(file);
      await fresh.replaceAll(
        const DomainData(
          categories: [Category(id: 'c', name: 'C', icon: 0, color: 0)],
          transactions: [
            Txn(
              id: 'old',
              type: 'expense',
              amount: 12.5,
              categoryId: 'c',
              date: 1,
              note: 'keep',
            ),
          ],
          loans: [],
          projects: [],
        ),
      );
      await fresh.close();
      final raw = sqlite3.sqlite3.open(file.path);
      raw.execute('DROP TABLE bills');
      raw.execute('ALTER TABLE transactions DROP COLUMN bill_id');
      raw.execute('ALTER TABLE transactions DROP COLUMN bill_due');
      for (final sql in extra) {
        raw.execute(sql);
      }
      raw.execute('PRAGMA user_version = 13');
      raw.close();
      return file;
    }

    Future<void> verify(File file) async {
      final d = _db(file);
      final data = await d.loadDomain();
      expect(data.transactions.single.note, 'keep');
      expect(data.transactions.single.billId, isNull);
      expect(data.bills, isEmpty);
      await d.upsertBill(
        const Bill(
          id: 'b',
          name: 'N',
          amount: 1,
          categoryId: 'c',
          anchor: '2026-01-01',
          skips: ['2026-02-01'],
          iconType: 'icon',
          iconValue: 'wifi',
        ),
        rev: 3,
        by: 'z',
      );
      expect((await d.loadDomain()).bills.single.skips, ['2026-02-01']);
      expect((await d.loadDomain()).bills.single.iconValue, 'wifi');
      expect((await d.loadRecordMeta())['bill/b']!.rev, 3);
      // Running the step again on an upgraded file is safe.
      await d.db.migration.onUpgrade(Migrator(d.db), 13, 14);
      expect(AppDb.dbSchemaVersion, 17);
    }

    test('v13 database upgrades to v14', () async => verify(await v13([])));

    test('an interrupted upgrade resumes', () async {
      // The table and one column landed before the process died.
      final file = await v13([
        'ALTER TABLE transactions ADD COLUMN bill_id TEXT NULL',
        'CREATE TABLE bills (id TEXT NOT NULL, ledger_id TEXT NOT NULL '
            "DEFAULT 'ledger_personal', name TEXT NOT NULL, "
            'amount REAL NOT NULL, category_id TEXT NOT NULL, '
            'mode TEXT NOT NULL, account_id TEXT NOT NULL DEFAULT \'\', '
            '"repeat" TEXT NOT NULL, cal TEXT NOT NULL, anchor TEXT NOT NULL, '
            'remind_days INTEGER NOT NULL DEFAULT 1, '
            'remind_minute INTEGER NOT NULL DEFAULT 540, '
            'active INTEGER NOT NULL DEFAULT 1, '
            'created_at INTEGER NOT NULL DEFAULT 0, '
            "skips TEXT NOT NULL DEFAULT '', rev INTEGER NOT NULL DEFAULT 0, "
            "rev_by TEXT NOT NULL DEFAULT '', PRIMARY KEY (id))",
      ]);
      await verify(file);
    });
  });

  test('prefs applyV2 keeps bills', () async {
    SharedPreferences.setMockInitialValues({});
    final p = PrefsDomainStore(await SharedPreferences.getInstance());
    const bill = Bill(
      id: 'b',
      name: 'N',
      amount: 1,
      categoryId: 'other',
      anchor: '2026-01-01',
    );
    await p.applyV2(
      data: const DomainData(
        categories: [],
        transactions: [],
        loans: [],
        projects: [],
        bills: [bill],
      ),
      meta: {},
      tombs: [],
    );
    expect((await p.loadDomain()).bills, [bill]);
    await p.deleteBill('b');
    expect((await p.loadDomain()).bills, isEmpty);
  });
}

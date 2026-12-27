// Statement rows through the sorter and the store: nothing twice, a bank asked
// once, "Not sure", and the time a long file takes. All data is made up.
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:expense/models.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/capture_sort.dart';
import 'package:expense/sync/sms_parse.dart';
import 'package:expense/sync/sms_scan.dart';
import 'package:expense/sync/statement_import.dart';
import 'package:expense/sync/statement_read.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// An eSewa-shaped row as [_file] writes it.
typedef _Row = ({String ref, int day, String text, double out, double into});

_Row _r(int ref, String text, {double out = 0, double into = 0, int day = 1}) =>
    (ref: 'REF$ref', day: day, text: text, out: out, into: into);

StatementRows _file(List<_Row> rows) => StatementRows(StatementKind.esewa, [
  for (final (i, r) in rows.indexed)
    (
      reading: _reading(r, i),
      sender: 'eSewa',
      body: '${r.ref} | ${r.text} | ${r.into > 0 ? 'in' : 'out'} | '
          '${r.out + r.into}',
      dateMs: DateTime(2026, 12, r.day, 10).millisecondsSinceEpoch,
    ),
]);

SmsReading _reading(_Row r, int i) {
  final bank = RegExp(r'(?:from|to) (.*BANK.*) LTD').firstMatch(r.text)?[1];
  final number = RegExp(r'to (\d+)$').firstMatch(r.text)?[1] ?? '';
  final name = bank == null
      ? ''
      : bank.split(' ').map((w) => w[0] + w.substring(1).toLowerCase())
            .join(' ');
  return SmsReading(
    candidate: SmsCandidate(
      id: 'row$i',
      sender: 'eSewa',
      body: r.text,
      date: DateTime(2026, 12, r.day, 10),
      amount: r.out + r.into,
      isIncome: r.into > 0,
      merchant: '',
      mode: 'ewallet',
      reference: r.ref,
      kind: bank == null ? MoneyKind.transfer : MoneyKind.load,
      other: number,
      otherName: name,
      otherBank: name,
    ),
  );
}

/// The same rows as a real eSewa sheet would read them, through a CSV.
StatementRows _csv(List<String> lines) =>
    readStatement(
          Uint8List.fromList(
            utf8.encode(
              'Date,Description,Debit,Credit,Reference\n${lines.join('\n')}\n',
            ),
          ),
          currency: 'NPR',
        )
        as StatementRows;

Future<ExpenseStore> _store() async {
  SharedPreferences.setMockInitialValues({});
  final s = ExpenseStore();
  await s.load();
  return s;
}

/// Adds everything ready, as the sheet's Add does.
Future<List<String>> _addReady(ExpenseStore s, CaptureSorted sorted) async {
  final built = buildCaptured(s, sorted.ready);
  await s.saveCaptured(entries: built.entries, records: built.records);
  return [for (final t in built.entries) t.id];
}

List<CaptureRow> _all(CaptureSorted s) => [...s.ready, ...s.check];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const lines = [
    '2026-12-01 09:00,Tea,30,,AA1001',
    '2026-12-01 09:05,Tea,30,,AA1002',
    '2026-12-02,Bus,25,,',
    '2026-12-02,Bus,25,,',
    '2026-12-03,Salary,,52000,AA1003',
  ];

  test('the same file twice adds nothing; twins are both offered', () async {
    final s = await _store();
    final first = statementSorter(s, _csv(lines))();
    // Alike rows of one file are each a payment, not a doubt.
    expect(first.ready, hasLength(5));
    expect(first.check, isEmpty);
    expect(first.already, 0);
    await _addReady(s, first);
    expect(s.transactions, hasLength(5));
    final again = statementSorter(s, _csv(lines))();
    expect(_all(again), isEmpty);
    expect(again.already, 5);
  });

  test('two exports that overlap add each payment once', () async {
    final s = await _store();
    await _addReady(s, statementSorter(s, _csv(lines.sublist(0, 4)))());
    final later = statementSorter(
      s,
      _csv([...lines.sublist(2), '2026-12-03,Milk,30,,AA1004']),
    )();
    expect(later.already, 2);
    expect(later.ready.map((r) => r.candidate.note).toSet(), {
      'Salary',
      'Milk',
    });
    expect(later.check, isEmpty);
  });

  test('undo takes the whole file back, and it can be imported again', () async {
    final s = await _store();
    final ids = await _addReady(s, statementSorter(s, _csv(lines))());
    expect(await s.undoCaptured(ids), isTrue);
    expect(s.transactions, isEmpty);
    final again = statementSorter(s, _csv(lines))();
    expect(again.ready, hasLength(5));
    expect(again.already, 0);
  });

  test('a typed entry that looks the same is checked first', () async {
    final s = await _store();
    await s.addTransaction(
      type: 'expense',
      amount: 25,
      categoryId: 'other',
      date: DateTime(2026, 12, 2, 8),
      note: 'ride',
      mode: 'cash',
    );
    final sorted = statementSorter(s, _csv(['2026-12-02,Bus,25,,']))();
    expect(sorted.check.single.doubt, Doubt.duplicate);
  });

  test('a bank is asked by name, remembered, and never a number', () async {
    final s = await _store();
    final file = _file([
      _r(1, 'Money transferred from SAMPLE BANK LTD.', into: 500, day: 1),
      _r(2, 'Money transferred from SAMPLE BANK LTD.', into: 700, day: 2),
      _r(3, 'Fund transferred to SAMPLE BANK LTD.', out: 100, day: 3),
    ]);
    var sorted = statementSorter(s, file)();
    expect(sorted.check.where((r) => r.askOwner), hasLength(3));
    await s.rememberBank('sample BANK', mine: true);
    sorted = statementSorter(s, file)();
    expect(sorted.check, isEmpty);
    expect(sorted.moved.map(moveTitle), [
      'Sample Bank to eSewa',
      'Sample Bank to eSewa',
      'eSewa to Sample Bank',
    ]);
    await s.rememberBank('Sample Bank', mine: false);
    sorted = statementSorter(s, file)();
    expect(sorted.moved, isEmpty);
    expect(sorted.ready, hasLength(3));
  });

  test('a saved name matches no number, and a number no name', () async {
    final s = await _store();
    // A name with digits in it, and a number.
    await s.rememberBank('Bank 9800000002', mine: true);
    await s.rememberAccount('1234', mine: true);
    final file = _file([
      _r(1, 'Money transferred to 9800000002', out: 50),
      _r(2, 'Money transferred from BANK 1234 LTD.', into: 60, day: 2),
    ]);
    final sorted = statementSorter(s, file)();
    expect(sorted.moved, isEmpty);
    expect(sorted.check.where((r) => r.askOwner), hasLength(2));
  });

  test('Not sure is left out, never paired, and stays so', () async {
    final s = await _store();
    final file = _file([
      _r(1, 'Money transferred from SAMPLE BANK LTD.', into: 500),
    ]);
    final asked = statementSorter(s, file)();
    final id = asked.check.single.record.id;
    final unsure = statementSorter(s, file)({id: null});
    expect(unsure.check, isEmpty);
    expect(unsure.ready, isEmpty);
    expect(unsure.moved, isEmpty);
    expect(unsure.skipped.single.record.id, id);
    await s.saveCaptured(
      entries: [],
      records: [unsure.skipped.single.record.copyWith(status: 'skipped')],
    );
    final again = statementSorter(s, file)();
    expect(again.check, isEmpty);
    expect(again.skipped, hasLength(1));
    // Left out is not "already added".
    expect(again.already, 0);
  });

  test('Dhadda’s own file: what is there already is not doubled', () async {
    final s = await _store();
    await s.addTransaction(
      type: 'expense',
      amount: 30,
      categoryId: 'food',
      date: DateTime(2026, 12, 1, 9, 0, 0, 5),
      note: 'tea',
      mode: 'cash',
    );
    const row = '2026-12-01T09:00:00.005,expense,30,Food,cash,tea';
    final file = readStatement(
          Uint8List.fromList(
            utf8.encode(
              'date,type,amount,category,mode,note\n$row\n$row\n'
              '2026-12-05T09:00:00.000,expense,99,Travel,ewallet,\n',
            ),
          ),
          currency: 'NPR',
        )
        as StatementRows;
    final sorted = statementSorter(s, file)();
    expect(sorted.already, 1);
    // One entry answers for one row; its twin is looked at, not dropped.
    expect(sorted.check.single.doubt, Doubt.duplicate);
    expect(sorted.ready, hasLength(1));
    final built = buildCaptured(s, sorted.ready);
    final ride = built.entries.singleWhere((t) => t.amount == 99);
    expect(ride.date, DateTime(2026, 12, 5, 9).millisecondsSinceEpoch);
    expect(s.categoryOf(ride.categoryId).name, 'Travel');
    expect(ride.accountId, s.accountIdForModeOrDefault('ewallet'));
  });

  test('money in and out of one wallet is not a move', () async {
    final s = await _store();
    final sorted = statementSorter(
      s,
      _file([
        _r(1, 'Fund transferred to Asha', out: 500),
        _r(2, 'Money transferred from Ravi', into: 500),
      ]),
    )();
    expect(sorted.moved, isEmpty);
    expect(sorted.ready, hasLength(2));
  });

  test('messages dealt with before are not counted for SMS', () async {
    final s = await _store();
    await _addReady(s, statementSorter(s, _csv(lines))());
    expect(statementSorter(s, _csv(lines))().already, 5);
    final asSms = sortCaptures(
      messages: _csv(lines).messages,
      known: s.captures,
      entries: s.transactions,
      mine: const [],
      notMine: const [],
    );
    expect(asSms.already, 0);
    expect(asSms.ready, isEmpty);
  });

  test('a long file can be read away from the screen', () async {
    final bytes = Uint8List.fromList(
      utf8.encode(
        [
          'Date,Description,Debit,Credit,Reference',
          for (var i = 0; i < 5000; i++) '2026-12-01,Shop $i,10,,AA${10000 + i}',
        ].join('\n'),
      ),
    );
    final read = await Isolate.run(
      () => readStatement(bytes, currency: 'NPR'),
    );
    expect((read as StatementRows).messages, hasLength(5000));
  });

  test('5,000 rows against 5,000 entries and 5,000 records', () {
    final start = DateTime(2026, 1, 1);
    String iso(int i) =>
        start.add(Duration(hours: i)).toIso8601String().substring(0, 16);
    // Few amounts, the worst case for matching.
    final file = _csv([
      for (var i = 0; i < 5000; i++)
        '${iso(i).replaceFirst('T', ' ')},Shop ${i % 40},'
            '${i.isEven ? '${10 + i % 7},' : ',${10 + i % 7}'},QQ${10000 + i}',
    ]);
    final entries = [
      for (var i = 0; i < 5000; i++)
        Txn(
          id: 'e$i',
          type: 'expense',
          amount: 1000.0 + i,
          categoryId: 'other',
          date: start.add(Duration(hours: i)).millisecondsSinceEpoch,
        ),
    ];
    final records = [
      for (var i = 0; i < 5000; i++)
        CaptureRecord(
          id: 'r$i',
          textKey: 't$i',
          refKey: 'k$i',
          amount: 10.0 + i % 7,
          isIncome: i.isOdd,
          date: start.add(Duration(hours: i)).millisecondsSinceEpoch,
          status: 'added',
        ),
    ];
    final watch = Stopwatch()..start();
    final sorted = sortCaptures(
      messages: file.messages,
      known: records,
      entries: entries,
      mine: const [],
      notMine: const [],
      file: true,
    );
    final ms = watch.elapsedMilliseconds;
    // ignore: avoid_print
    print('sorting 5000 rows: $ms ms (${sorted.ready.length} ready, '
        '${sorted.check.length} to check)');
    expect(sorted.ready.length + sorted.check.length, 5000);
    expect(ms, lessThan(10000));
  });
}

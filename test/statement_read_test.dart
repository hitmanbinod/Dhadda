// The statement readers. Every name, number and code here is made up, and the
// .xls fixture is a file Excel saved with invented rows.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:expense/sync/sms_parse.dart';
import 'package:expense/sync/statement_csv.dart';
import 'package:expense/sync/statement_read.dart';
import 'package:expense/sync/statement_xls.dart';
import 'package:flutter_test/flutter_test.dart';

final _xls = File('test/fixtures/esewa_statement.xls').readAsBytesSync();

Uint8List _bytes(String s) => Uint8List.fromList(utf8.encode(s));

StatementResult _read(String csv, {String currency = 'NPR', bool? dayFirst}) =>
    readStatement(_bytes(csv), currency: currency, dayFirst: dayFirst);

List<SmsCandidate> _rows(StatementResult r) => [
  for (final m in (r as StatementRows).messages)
    if (m.reading.candidate != null) m.reading.candidate!,
];

StatementProblem _problem(StatementResult r) =>
    (r as StatementRefused).problem;

const _bank = 'Date,Description,Debit,Credit,Balance\n';

void main() {
  group('eSewa', () {
    test('the fixture: rows, wording, the cancelled one left out', () {
      final r = readStatement(_xls, currency: 'NPR') as StatementRows;
      expect(r.kind, StatementKind.esewa);
      expect(r.messages, hasLength(8));
      final left = r.messages.where((m) => m.reading.leftOut != null).single;
      expect(left.reading.leftOut, LeftOut.notCompleted);
      expect(left.body, 'Paid for Sample Shop 7 · CANCELED');
      final rows = _rows(r);
      final shop = rows.singleWhere((c) => c.merchant == 'नमुना पसल 6');
      expect(shop.amount, 70.5);
      expect(shop.isIncome, isFalse);
      expect(shop.mode, 'ewallet');
      expect(shop.reference, 'REF0000006');
      expect(shop.date, DateTime(2026, 12, 18, 0, 6));
      final load = rows.where((c) => c.kind == MoneyKind.load).toList();
      expect(load, hasLength(2));
      expect(load.first.otherBank, 'Sample Bank');
      expect(load.first.otherName, 'Sample Bank');
      expect(load.first.isIncome, isTrue);
      // Stable from one export to the next.
      expect(
        (readStatement(_xls, currency: 'NPR') as StatementRows).messages
            .map((m) => m.body),
        r.messages.map((m) => m.body),
      );
    });

    test('another currency is refused', () {
      final r = readStatement(_xls, currency: 'USD') as StatementRefused;
      expect(r.problem, StatementProblem.otherCurrency);
      expect(r.currency, 'NPR');
    });

    test('a balance that does not add up refuses an unfiltered file', () {
      final broken = _replaced(_xls, '999,919.00', '999,918.00');
      expect(
        _problem(readStatement(broken, currency: 'NPR')),
        StatementProblem.unreadable,
      );
      // The same file, filtered: its balances are not expected to follow.
      final filtered = _replaced(broken, 'ALL', 'App');
      expect(readStatement(filtered, currency: 'NPR'), isA<StatementRows>());
    });

    test('a damaged copy is refused or read, never anything else', () {
      final random = Random(7);
      final watch = Stopwatch()..start();
      var refused = 0;
      for (var k = 0; k < 1000; k++) {
        var b = Uint8List.fromList(_xls);
        for (var j = 0; j < 1 + k % 12; j++) {
          // Half the damage in the tables at the start and the end.
          final at = switch (j % 3) {
            0 => random.nextInt(600),
            1 => b.length - 1 - random.nextInt(3000),
            _ => random.nextInt(b.length),
          };
          b[at] = k.isEven ? random.nextInt(256) : 0xFF;
        }
        if (k % 5 == 0) {
          b = Uint8List.sublistView(b, 0, random.nextInt(b.length));
        }
        try {
          readXlsSheet(b);
        } on XlsDamaged {
          refused++;
        }
        readStatement(b, currency: 'NPR');
      }
      // ignore: avoid_print
      print('1000 damaged files: $refused refused, '
          '${watch.elapsedMilliseconds} ms');
      expect(refused, greaterThan(50));
      expect(watch.elapsed, lessThan(const Duration(seconds: 60)));
    });
  });

  group('text files', () {
    test('quotes, newlines in fields, CRLF and BOM', () {
      expect(
        parseCsv('a,"b ""c""","d\r\ne",\r\n1,2,3,4\r\n\r\n', ','),
        [
          ['a', 'b "c"', 'd\r\ne', ''],
          ['1', '2', '3', '4'],
        ],
      );
      expect(decodeText(Uint8List.fromList([0xEF, 0xBB, 0xBF, 0x61])), 'a');
    });

    test('UTF-16 by its mark, latin1 when not UTF-8', () {
      Uint8List utf16(String s, {required bool little}) => Uint8List.fromList([
        ...little ? [0xFF, 0xFE] : [0xFE, 0xFF],
        for (final c in s.codeUnits)
          ...little ? [c & 0xFF, c >> 8] : [c >> 8, c & 0xFF],
      ]);
      for (final little in [true, false]) {
        expect(decodeText(utf16('पसल', little: little)), 'पसल');
      }
      expect(decodeText(Uint8List.fromList([0x43, 0x61, 0x66, 0xE9])), 'Café');
    });

    for (final sep in [',', ';', '\t']) {
      test('separator ${sep == '\t' ? 'tab' : sep}', () {
        final csv = [
          ['Statement of account'],
          ['Txn Date', 'Particulars', 'Withdrawal(s)', 'Deposit(s)', 'Ref No'],
          ['2026-12-18', 'CORNER BAKERY', '220.00', '', 'AB1001'],
          ['2026-12-19 14:05', 'SALARY', '', '"52,000.00"', 'AB1002'],
          ['', 'Total', '220.00', '"52,000.00"', ''],
        ].map((r) => r.join(sep)).join('\r\n');
        final rows = _rows(_read(csv));
        expect(rows, hasLength(2));
        expect(rows[0].amount, 220);
        expect(rows[0].note, 'CORNER BAKERY');
        expect(rows[0].mode, 'bank');
        expect(rows[0].date, DateTime(2026, 12, 18, 12));
        expect(rows[1].isIncome, isTrue);
        expect(rows[1].amount, 52000);
        expect(rows[1].date, DateTime(2026, 12, 19, 14, 5));
      });
    }

    test('one amount column: signs, parentheses, trailing minus, type', () {
      final signed = _rows(
        _read(
          'Date,Description,Amount\n'
          '18-Dec-2026,a,(10.00)\n'
          '18.12.2026,b,20.00-\n'
          '2026/12/18,c,-30\n'
          '18 Dec 2026,d,40\n'
          '"Dec 18, 2026",e,"Rs. 1,23,456.5"\n',
        ),
      );
      expect(signed.map((c) => c.isIncome), [false, false, false, true, true]);
      expect(signed.last.amount, 123456.5);
      final typed = _rows(
        _read(
          'Date,Narration,Amount,Dr/Cr\n'
          '2026-12-18,a,10,DR\n'
          '2026-12-18,b,20,Cr\n',
        ),
      );
      expect(typed.map((c) => c.isIncome), [false, true]);
    });

    test('an unsigned column with no direction is never guessed', () {
      expect(
        _problem(_read('Date,Description,Amount\n2026-12-18,a,10\n')),
        StatementProblem.missingColumn,
      );
      expect(
        _problem(
          _read('Date,Type,Amount\n2026-12-18,ATM,10\n'),
        ),
        StatementProblem.missingColumn,
      );
    });

    test('refusals', () {
      expect(
        _problem(_read('hello, this is a letter\nwith two lines\n')),
        StatementProblem.notAStatement,
      );
      expect(
        _problem(_read('%PDF-1.7\n')),
        StatementProblem.notAStatement,
      );
      expect(
        _problem(_read('Date,Description,Balance\n2026-12-18,a,10\n')),
        StatementProblem.missingColumn,
      );
      expect(
        _problem(
          readStatement(Uint8List(statementMaxBytes + 1), currency: 'NPR'),
        ),
        StatementProblem.notAStatement,
      );
      for (final bad in [
        '2026-12-18,a,12,50,,',
        '2026-12-18,a,"12,50",,',
        '2026-12-18,a,ten,,',
        '2026-12-18,a,10,10,',
        '2026-12-18,a,,,',
        '2026-13-18,a,10,,',
        '2026-12-18 noon,a,10,,',
        // A BS date is not read.
        '2083-09-03,a,10,,',
      ]) {
        expect(
          _problem(_read('$_bank$bad\n')),
          StatementProblem.unreadable,
          reason: bad,
        );
      }
      // Balance lines with no money moved are passed over.
      expect(
        _rows(
          _read(
            '${_bank}2026-12-01,Opening Balance,,,500\n'
            '2026-12-18,a,10,,490\n'
            'Generated on 19/12/2026\n',
          ),
        ),
        hasLength(1),
      );
    });

    test('a currency of its own', () {
      for (final csv in [
        'Date,Description,Debit,Credit,Currency\n2026-12-18,a,10,,USD\n',
        'Date,Description,Debit (USD),Credit (USD)\n2026-12-18,a,10,\n',
      ]) {
        final r = _read(csv) as StatementRefused;
        expect(r.problem, StatementProblem.otherCurrency);
        expect(r.currency, 'USD');
        expect(_read(csv, currency: 'USD'), isA<StatementRows>());
      }
      expect(
        _rows(
          _read(
            'Date,Description,Debit,Credit,Currency\n2026-12-18,a,10,,NRs.\n',
          ),
        ),
        hasLength(1),
      );
    });

    test('Devanagari digits', () {
      final row = _rows(
        _read('$_bank२०२६-१२-१८,पसल,१२०.५०,,\n'),
      ).single;
      expect(row.amount, 120.5);
      expect(row.date.day, 18);
    });

    test('date order: settled by the file, else asked', () {
      final settled = _rows(
        _read('${_bank}04/12/2026,a,10,,\n13/12/2026,b,10,,\n'),
      );
      expect(settled.first.date, DateTime(2026, 12, 4, 12));
      final monthFirst = _rows(
        _read('${_bank}04/12/2026,a,10,,\n04/13/2026,b,10,,\n'),
      );
      expect(monthFirst.first.date, DateTime(2026, 4, 12, 12));
      expect(
        _problem(_read('${_bank}13/12/2026,a,10,,\n12/13/2026,b,10,,\n')),
        StatementProblem.unreadable,
      );
      const open = '${_bank}04/12/26,a,10,,\n';
      final ask = _read(open) as StatementAskDate;
      expect(ask.sample, '04/12/26');
      expect(ask.dayFirst, DateTime(2026, 12, 4, 12));
      expect(ask.monthFirst, DateTime(2026, 4, 12, 12));
      expect(
        _rows(_read(open, dayFirst: false)).single.date,
        DateTime(2026, 4, 12, 12),
      );
      // Dots are written day first.
      expect(
        _rows(_read('${_bank}04.12.2026,a,10,,\n')).single.date.month,
        12,
      );
    });

    test('rows that are alike are numbered, and each kept', () {
      final r = _read(
        '${_bank}2026-12-18,Tea,30,,100\n2026-12-18,Tea,30,,70\n',
      ) as StatementRows;
      expect(r.messages.map((m) => m.body).toSet(), hasLength(2));
    });

    test('Dhadda’s own file', () {
      final r = _read(
        'date,type,amount,category,mode,note,account\n'
        '2026-12-18T09:30:05.123,expense,120,Food,cash,"tea, snacks",Wallet A\n'
        '2026-12-18T10:00:00.000,income,52000,Salary,bank,,\n',
      ) as StatementRows;
      expect(r.kind, StatementKind.dhadda);
      final rows = _rows(r);
      expect(rows.first.category, 'Food');
      expect(rows.first.account, 'Wallet A');
      expect(rows.first.note, 'tea, snacks');
      expect(rows.first.date, DateTime(2026, 12, 18, 9, 30, 5, 123));
      expect(rows.last.isIncome, isTrue);
      expect(
        _problem(
          _read('date,type,amount,category,mode,note\nx,expense,1,a,cash,\n'),
        ),
        StatementProblem.unreadable,
      );
    });
  });
}

/// [bytes] with every [from] written as [to], which is as long.
Uint8List _replaced(Uint8List bytes, String from, String to) {
  assert(from.length == to.length);
  final text = latin1.decode(bytes).replaceAll(from, to);
  return Uint8List.fromList(latin1.encode(text));
}

import 'dart:typed_data';

import 'sms_banks.dart';
import 'sms_parse.dart';
import 'statement_csv.dart';
import 'statement_xls.dart';

/// Reads a statement file into the messages the sorter takes. What the file
/// is comes from its content, never its name. All or nothing: one row that
/// cannot be read refuses the file. Pure Dart.

const statementMaxBytes = 10 * 1024 * 1024;

enum StatementKind { esewa, dhadda, csv }

enum StatementProblem { notAStatement, missingColumn, otherCurrency, unreadable }

typedef StatementMessage = ({
  SmsReading reading,
  String sender,
  String body,
  int dateMs,
});

sealed class StatementResult {
  const StatementResult();
}

class StatementRows extends StatementResult {
  final StatementKind kind;
  final List<StatementMessage> messages;

  const StatementRows(this.kind, this.messages);
}

/// Every date in the file reads both ways; [readStatement] again with
/// `dayFirst` given.
class StatementAskDate extends StatementResult {
  /// As the file writes it.
  final String sample;
  final DateTime dayFirst;
  final DateTime monthFirst;

  const StatementAskDate(this.sample, this.dayFirst, this.monthFirst);
}

class StatementRefused extends StatementResult {
  final StatementProblem problem;

  /// The file's currency, for [StatementProblem.otherCurrency].
  final String currency;

  const StatementRefused(this.problem, [this.currency = '']);
}

class _Refuse implements Exception {
  final StatementProblem problem;
  final String currency;

  const _Refuse(this.problem, [this.currency = '']);
}

Never _refuse(StatementProblem problem, [String currency = '']) =>
    throw _Refuse(problem, currency);

/// [currency] is the app's. [dayFirst] answers [StatementAskDate].
StatementResult readStatement(
  Uint8List bytes, {
  required String currency,
  bool? dayFirst,
}) {
  try {
    if (bytes.length > statementMaxBytes) {
      _refuse(StatementProblem.notAStatement);
    }
    if (looksLikeXls(bytes)) return _esewa(readXlsSheet(bytes), currency);
    final text = decodeText(bytes);
    if (text.contains('\u0000') ||
        text.startsWith('%PDF') ||
        text.startsWith('PK\u0003')) {
      _refuse(StatementProblem.notAStatement);
    }
    return _dhadda(text) ?? _csv(text, currency, dayFirst);
  } on XlsDamaged {
    return const StatementRefused(StatementProblem.notAStatement);
  } on _Refuse catch (e) {
    return StatementRefused(e.problem, e.currency);
  }
}

// ---------- shared ----------

final _devanagari = RegExp('[०-९]');

String _plainDigits(String s) => s.contains(_devanagari)
    ? s.replaceAllMapped(
        _devanagari,
        (m) => '${m[0]!.codeUnitAt(0) - 0x0966}',
      )
    : s;

// Grouped as thousands or as lakhs, else no commas: "12,50" is refused rather
// than read as 1250.
final _amountShape = RegExp(
  r'^(?:\d{1,3}(?:(?:,\d{2,3})*,\d{3})?|\d+)(?:\.\d{0,4})?$',
);
final _currencyMark = RegExp(
  r'^(?:npr|nrs|inr|usd|eur|gbp|aud|cad|aed|jpy|cny|rs|रू|रु|[$€£₹¥])\.?\s*',
  caseSensitive: false,
);
final _sideMark = RegExp(r'\s*\b(dr|cr)\b\.?$', caseSensitive: false);

/// Paisa, signed. [signed] when the cell itself says which way it went.
typedef _Amount = ({int paisa, bool signed});

/// Empty and "-" are zero; null when it is not an amount.
_Amount? _amount(String cell) {
  var s = _plainDigits(cell).trim();
  if (s.isEmpty || s == '-') return (paisa: 0, signed: false);
  var sign = 1;
  var signed = false;
  void mark(int to) {
    sign = to;
    signed = true;
  }

  final side = _sideMark.firstMatch(s);
  if (side != null) {
    mark(side[1]!.toLowerCase() == 'dr' ? -1 : 1);
    s = s.substring(0, side.start).trim();
  }
  if (s.startsWith('(') && s.endsWith(')') && s.length > 2) {
    mark(-1);
    s = s.substring(1, s.length - 1).trim();
  }
  for (var twice = 0; twice < 2; twice++) {
    if (s.startsWith('-') || s.startsWith('\u2212')) {
      mark(-1);
      s = s.substring(1).trim();
    } else if (s.startsWith('+')) {
      mark(1);
      s = s.substring(1).trim();
    }
    s = s.replaceFirst(_currencyMark, '');
  }
  if (s.endsWith('-')) {
    mark(-1);
    s = s.substring(0, s.length - 1).trim();
  }
  if (!_amountShape.hasMatch(s)) return null;
  final value = double.parse(s.replaceAll(',', ''));
  if (value > 1e12) return null;
  return (paisa: (value * 100).round() * sign, signed: signed);
}

final _spaces = RegExp(r'\s+');

String _clean(String s) => s.replaceAll(_spaces, ' ').trim();

/// Numbers rows that are alike, so each is its own payment and a second
/// import of the file finds the same ones.
class _Seen {
  final _count = <String, int>{};

  int next(String key) => _count[key] = (_count[key] ?? 0) + 1;
}

StatementMessage _message(
  String sender,
  String body,
  DateTime date, {
  required int row,
  required int paisa,
  required bool income,
  required String mode,
  String merchant = '',
  String note = '',
  String reference = '',
  MoneyKind kind = MoneyKind.payment,
  String other = '',
  String bank = '',
  String category = '',
  String account = '',
}) => (
  reading: SmsReading(
    candidate: SmsCandidate(
      id: 'row$row',
      sender: sender,
      body: body,
      date: date,
      amount: paisa / 100,
      isIncome: income,
      merchant: merchant,
      mode: mode,
      note: note,
      reference: reference,
      kind: kind,
      other: other,
      otherName: bank,
      otherBank: bank,
      category: category,
      account: account,
    ),
  ),
  sender: sender,
  body: body,
  dateMs: date.millisecondsSinceEpoch,
);

// ---------- eSewa ----------

final _esewaDate = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})(?::(\d{2})(?:\.\d+)?)?$',
);
final _paidFor = RegExp(r'^paid for\s+(.+)$', caseSensitive: false);
final _movedTo = RegExp(
  r'^(?:money|fund)s? transferred to\s+(.+)$',
  caseSensitive: false,
);
final _movedFrom = RegExp(
  r'^(?:money|fund)s? transferred from\s+(.+)$',
  caseSensitive: false,
);
final _bankish = RegExp(
  r'\b(?:bank|bikas|development|finance|laghubitta)\b|\b(?:ltd|limited)\b\.?$',
  caseSensitive: false,
);
// Only the wallet's own charge: "Exam fee" is a payment.
final _chargeWord = RegExp(
  r'^(?:(?:bank|fund|money|wallet)\s+)?(?:transfer|transaction|service|bank)'
  r'\s+(?:charges?|fees?)$',
  caseSensitive: false,
);
final _refundWord = RegExp(
  r'\b(?:refund(?:ed)?|reversal|reversed)\b',
  caseSensitive: false,
);
final _numberOnly = RegExp(r'^[\d*#Xx]{4,}$');

StatementRows _esewa(List<Map<int, String>> rows, String currency) {
  String low(String? s) => (s ?? '').trim().toLowerCase();
  final head = rows.indexWhere((r) {
    final names = r.values.map(low).toSet();
    return names.contains('reference code') && names.contains('balance (npr)');
  });
  if (head < 0) _refuse(StatementProblem.notAStatement);
  if (currency != 'NPR') _refuse(StatementProblem.otherCurrency, 'NPR');
  final at = {for (final e in rows[head].entries) low(e.value): e.key};
  int column(String name) =>
      at[name] ?? _refuse(StatementProblem.missingColumn);
  final refAt = column('reference code');
  final dateAt = column('date time');
  final textAt = column('description');
  final outAt = column('dr.');
  final inAt = column('cr.');
  final statusAt = column('status');
  final balanceAt = column('balance (npr)');

  final labels = <String, String>{};
  for (final r in rows.take(head)) {
    for (final e in r.entries) {
      labels[low(e.value).replaceAll(':', '')] = low(r[e.key + 1]);
    }
  }
  // A filtered file leaves payments out, so its balances cannot add up.
  final whole = labels['channel'] == 'all' && labels['dr/cr'] == 'all';

  final out = <StatementMessage>[];
  final seen = _Seen();
  // Newest first: what each older payment must have left behind.
  int? balance, spent;
  var row = 0;
  for (final r in rows.skip(head + 1)) {
    String cell(int c) => _clean(r[c] ?? '');
    final reference = cell(refAt);
    if (reference.isEmpty) break;
    final m = _esewaDate.firstMatch(cell(dateAt));
    if (m == null) _refuse(StatementProblem.unreadable);
    final date = DateTime(
      int.parse(m[1]!),
      int.parse(m[2]!),
      int.parse(m[3]!),
      int.parse(m[4]!),
      int.parse(m[5]!),
      int.parse(m[6] ?? '0'),
    );
    final text = cell(textAt);
    final status = cell(statusAt);
    if (status.toUpperCase() != 'COMPLETE') {
      final line = '$text · $status';
      out.add((
        reading: const SmsReading(leftOut: LeftOut.notCompleted),
        sender: 'eSewa',
        body: line,
        dateMs: date.millisecondsSinceEpoch,
      ));
      continue;
    }
    final dr = _amount(cell(outAt)), cr = _amount(cell(inAt));
    if (dr == null || cr == null || (dr.paisa == 0) == (cr.paisa == 0)) {
      _refuse(StatementProblem.unreadable);
    }
    final income = cr.paisa != 0;
    final paisa = (income ? cr.paisa : dr.paisa).abs();
    if (whole) {
      final left = _amount(cell(balanceAt));
      if (left == null) _refuse(StatementProblem.unreadable);
      // The newer row's balance is this one's, plus what the newer one did.
      if (balance != null && left.paisa + spent! != balance) {
        _refuse(StatementProblem.unreadable);
      }
      balance = left.paisa;
      spent = income ? paisa : -paisa;
    }

    final n = seen.next('$reference|$paisa|$income');
    final body = [
      reference,
      text,
      income ? 'in' : 'out',
      paisa,
      if (n > 1) n,
    ].join(' | ');

    var merchant = '', note = '', other = '', bank = '';
    var kind = MoneyKind.payment;
    RegExpMatch? told;
    if (_refundWord.hasMatch(text)) {
      kind = MoneyKind.refund;
      note = text;
    } else if ((told = _paidFor.firstMatch(text)) != null) {
      merchant = tidyName(told![1]!);
    } else if ((told =
            (_movedTo.firstMatch(text) ?? _movedFrom.firstMatch(text))) !=
        null) {
      final who = told![1]!.trim();
      kind = MoneyKind.transfer;
      if (_numberOnly.hasMatch(who)) {
        other = who.replaceAll(RegExp('[Xx#]'), '*');
      } else if (_bankish.hasMatch(who)) {
        kind = MoneyKind.load;
        bank = tidyName(who);
      } else {
        merchant = tidyName(who);
      }
    } else if (_chargeWord.hasMatch(text)) {
      note = kBankCharge;
    } else {
      note = text;
    }
    out.add(
      _message(
        'eSewa',
        body,
        date,
        row: row++,
        paisa: paisa,
        income: income,
        mode: 'ewallet',
        merchant: merchant,
        note: note,
        reference: n > 1 ? '$reference#$n' : reference,
        kind: kind,
        other: other,
        bank: bank,
      ),
    );
  }
  return StatementRows(StatementKind.esewa, out);
}

// ---------- Dhadda's own CSV ----------

const _ownColumns = ['date', 'type', 'amount', 'category', 'mode', 'note'];

/// Null when the file is not one Dhadda wrote.
StatementRows? _dhadda(String text) {
  final end = text.indexOf('\n');
  final first = (end < 0 ? text : text.substring(0, end)).trim();
  final columns = first.split(',');
  if (columns.length < 6 ||
      columns.length > 7 ||
      (columns.length == 7 && columns[6] != 'account') ||
      columns.take(6).join(',') != _ownColumns.join(',')) {
    return null;
  }
  final out = <StatementMessage>[];
  final seen = _Seen();
  var row = 0;
  for (final r in parseCsv(text, ',').skip(1)) {
    if (r.length < 6) _refuse(StatementProblem.unreadable);
    final date = DateTime.tryParse(r[0].trim());
    final type = r[1].trim();
    final amount = _amount(r[2]);
    if (date == null ||
        (type != 'expense' && type != 'income') ||
        amount == null ||
        amount.paisa <= 0) {
      _refuse(StatementProblem.unreadable);
    }
    final category = r[3], mode = r[4].trim(), note = r[5];
    final account = r.length > 6 ? r[6] : '';
    final key = [
      date.toIso8601String(),
      type,
      amount.paisa,
      category,
      note,
    ].join(' | ');
    final n = seen.next(key);
    out.add(
      _message(
        'Dhadda',
        n > 1 ? '$key | $n' : key,
        date,
        row: row++,
        paisa: amount.paisa,
        income: type == 'income',
        mode: const {'cash', 'bank', 'card', 'ewallet'}.contains(mode)
            ? mode
            : 'cash',
        note: note,
        category: category,
        account: account,
      ),
    );
  }
  return StatementRows(StatementKind.dhadda, out);
}

// ---------- any other CSV ----------

const _headings = <String, List<String>>{
  // The first name found wins: the day it happened before the day it cleared.
  'date': [
    'date',
    'transaction date',
    'txn date',
    'trans date',
    'tran date',
    'date time',
    'posting date',
    'posted date',
    'value date',
  ],
  'text': [
    'description',
    'particulars',
    'narration',
    'details',
    'remarks',
    'transaction details',
    'transaction description',
    'memo',
    'payee',
  ],
  'out': [
    'debit',
    'debits',
    'withdrawal',
    'withdrawals',
    'withdraw',
    'dr',
    'paid out',
    'money out',
    'debit amount',
    'withdrawal amount',
    'dr amount',
  ],
  'in': [
    'credit',
    'credits',
    'deposit',
    'deposits',
    'cr',
    'paid in',
    'money in',
    'credit amount',
    'deposit amount',
    'cr amount',
  ],
  'amount': ['amount', 'transaction amount', 'txn amount', 'amt'],
  'type': [
    'type',
    'dr cr',
    'cr dr',
    'direction',
    'debit credit',
    'transaction type',
  ],
  'reference': [
    'reference',
    'ref',
    'ref no',
    'reference no',
    'reference number',
    'reference code',
    'transaction id',
    'txn id',
  ],
  'balance': ['balance', 'running balance', 'closing balance'],
  'currency': ['currency', 'ccy'],
};

const _currencies = {
  'npr', 'inr', 'usd', 'eur', 'gbp', 'aud', 'cad', 'aed', 'jpy', 'cny', //
};
final _bracket = RegExp(r'\(([^)]*)\)');
final _notWord = RegExp('[^a-z0-9]+');

typedef _Head = ({Map<String, int> at, String currency});

_Head _head(List<String> cells) {
  final names = <String, int>{};
  var currency = '';
  for (var i = 0; i < cells.length && i < 40; i++) {
    var s = cells[i].toLowerCase().replaceAll('(s)', 's');
    for (final m in _bracket.allMatches(s)) {
      final code = m[1]!.trim();
      if (_currencies.contains(code)) currency = code.toUpperCase();
    }
    s = s.replaceAll(_bracket, ' ').replaceAll(_notWord, ' ').trim();
    names.putIfAbsent(s, () => i);
  }
  final at = <String, int>{};
  for (final entry in _headings.entries) {
    for (final name in entry.value) {
      final i = names[name];
      if (i == null) continue;
      at[entry.key] = i;
      break;
    }
  }
  return (at: at, currency: currency);
}

bool _complete(Map<String, int> at) =>
    at.containsKey('date') &&
    (at.containsKey('amount') ||
        (at.containsKey('out') && at.containsKey('in')));

const _months = [
  'jan', 'feb', 'mar', 'apr', 'may', 'jun', //
  'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
];

final _isoDate = RegExp(r'^(\d{4})([-/.])(\d{1,2})\2(\d{1,2})');
final _numberDate = RegExp(r'^(\d{1,2})([-/.])(\d{1,2})\2(\d{4}|\d{2})(?!\d)');
final _namedDate = RegExp(
  r'^(\d{1,2})[- /]([A-Za-z]{3,9})\.?[- /,]+(\d{4}|\d{2})(?!\d)',
);
final _monthFirstName = RegExp(r'^([A-Za-z]{3,9})\.? (\d{1,2}),? (\d{4})');
final _time = RegExp(
  r'^(?:[ T,]+(\d{1,2}):(\d{2})(?::(\d{2})(?:\.\d+)?)?\s*([AaPp])?\.?[Mm]?\.?'
  r'\s*(?:Z|[+-]\d\d:?\d\d)?)?$',
);
final _startsWithDigit = RegExp(r'^\d');

/// A date as written. When [swappable], [a] and [b] are day and month in an
/// order not yet known; otherwise [a] is the day and [b] the month.
typedef _Date = ({
  int year,
  int a,
  int b,
  bool swappable,
  int hour,
  int minute,
  int second,
});

_Date? _date(String cell) {
  int year, a, b;
  var swappable = false;
  Match? m;
  if ((m = _isoDate.firstMatch(cell)) != null) {
    year = int.parse(m![1]!);
    b = int.parse(m[3]!);
    a = int.parse(m[4]!);
  } else if ((m = _numberDate.firstMatch(cell)) != null) {
    a = int.parse(m![1]!);
    b = int.parse(m[3]!);
    year = int.parse(m[4]!);
    // With dots the day is always written first.
    swappable = m[2] != '.';
  } else if ((m = _namedDate.firstMatch(cell)) != null) {
    a = int.parse(m![1]!);
    b = _months.indexOf(m[2]!.substring(0, 3).toLowerCase()) + 1;
    year = int.parse(m[3]!);
  } else if ((m = _monthFirstName.firstMatch(cell)) != null) {
    a = int.parse(m![2]!);
    b = _months.indexOf(m[1]!.substring(0, 3).toLowerCase()) + 1;
    year = int.parse(m[3]!);
  } else {
    return null;
  }
  final time = _time.firstMatch(cell.substring(m.end));
  if (time == null) return null;
  // A day given no time sits in its middle.
  var hour = 12, minute = 0, second = 0;
  if (time[1] != null) {
    hour = int.parse(time[1]!);
    minute = int.parse(time[2]!);
    second = int.parse(time[3] ?? '0');
    final half = time[4]?.toLowerCase();
    if (half != null) hour = hour % 12 + (half == 'p' ? 12 : 0);
    if (hour > 23 || minute > 59 || second > 59) return null;
  }
  return (
    year: year < 100 ? 2000 + year : year,
    a: a,
    b: b,
    swappable: swappable,
    hour: hour,
    minute: minute,
    second: second,
  );
}

/// Null when there is no such day.
DateTime? _day(_Date d, bool dayFirst) {
  final day = d.swappable && !dayFirst ? d.b : d.a;
  final month = d.swappable && !dayFirst ? d.a : d.b;
  // A year far ahead is a BS date, which is not read.
  if (d.year < 1990 || d.year > DateTime.now().year + 1) return null;
  if (month < 1 || month > 12 || day < 1) return null;
  final date = DateTime(d.year, month, day, d.hour, d.minute, d.second);
  return date.day == day && date.month == month ? date : null;
}

final _balanceLine = RegExp(
  r'\b(?:opening|closing|balance|brought forward|carried forward|total)\b|'
  r'\b[bc]/f\b',
  caseSensitive: false,
);
const _outWords = {'dr', 'd', 'debit', 'withdrawal', 'out', 'expense'};
const _inWords = {'cr', 'c', 'credit', 'deposit', 'in', 'income'};

typedef _Line = ({
  _Date date,
  String written,
  String text,
  String reference,
  _Amount amount,
  bool? income,
});

StatementResult _csv(String text, String currency, bool? dayFirst) {
  List<List<String>>? rows;
  var head = -1;
  _Head? found;
  var partly = false;
  for (final separator in const [',', ';', '\t']) {
    final top = parseCsv(text, separator, maxRows: 30);
    for (var i = 0; i < top.length && found == null; i++) {
      final h = _head(top[i]);
      if (_complete(h.at)) {
        found = h;
        head = i;
        rows = parseCsv(text, separator);
      } else if (h.at.length >= 2) {
        partly = true;
      }
    }
    if (found != null) break;
  }
  if (found == null) {
    _refuse(
      partly ? StatementProblem.missingColumn : StatementProblem.notAStatement,
    );
  }
  if (found.currency.isNotEmpty && found.currency != currency) {
    _refuse(StatementProblem.otherCurrency, found.currency);
  }

  final at = found.at;
  final single = !(at.containsKey('out') && at.containsKey('in'));
  final lines = <_Line>[];
  var typed = at.containsKey('type');
  var anySigned = false;
  for (final r in rows!.skip(head + 1)) {
    String cell(String name) {
      final i = at[name];
      return i == null || i >= r.length ? '' : _clean(r[i]);
    }

    final written = _plainDigits(cell('date'));
    final date = _date(written);
    if (date == null) {
      // Totals and footers carry no date.
      if (_startsWithDigit.hasMatch(written)) {
        _refuse(StatementProblem.unreadable);
      }
      continue;
    }
    final own = cell('currency').toUpperCase().replaceAll('.', '');
    final code = own == 'NRS' ? 'NPR' : own;
    if (code.isNotEmpty &&
        code != currency &&
        !(code == 'RS' && (currency == 'NPR' || currency == 'INR'))) {
      _refuse(StatementProblem.otherCurrency, code);
    }
    final description = cell('text');
    final _Amount amount;
    bool? income;
    if (single) {
      final value = _amount(cell('amount'));
      if (value == null) _refuse(StatementProblem.unreadable);
      if (value.paisa == 0) {
        if (cell('amount').isEmpty && !_balanceLine.hasMatch(description)) {
          _refuse(StatementProblem.unreadable);
        }
        continue;
      }
      amount = value;
      anySigned = anySigned || value.signed;
      final side = cell('type').toLowerCase().replaceAll('.', '');
      if (_inWords.contains(side)) {
        income = true;
      } else if (_outWords.contains(side)) {
        income = false;
      } else {
        typed = false;
      }
    } else {
      final dr = _amount(cell('out')), cr = _amount(cell('in'));
      if (dr == null || cr == null || (dr.paisa != 0 && cr.paisa != 0)) {
        _refuse(StatementProblem.unreadable);
      }
      if (dr.paisa == 0 && cr.paisa == 0) {
        if (cell('out').isEmpty &&
            cell('in').isEmpty &&
            !_balanceLine.hasMatch(description)) {
          _refuse(StatementProblem.unreadable);
        }
        continue;
      }
      income = cr.paisa != 0;
      amount = income ? cr : dr;
    }
    final reference = cell('reference');
    lines.add((
      date: date,
      written: written,
      text: description,
      // Short marks such as "ATM" are not references.
      reference: reference.length >= 4 && reference.contains(RegExp(r'\d'))
          ? reference
          : '',
      amount: amount,
      income: income,
    ));
  }
  // One unsigned column and nothing else: the direction is never guessed.
  if (single && !typed && !anySigned && lines.isNotEmpty) {
    _refuse(StatementProblem.missingColumn);
  }

  var first = false, second = false;
  _Line? either;
  for (final line in lines) {
    final d = line.date;
    if (!d.swappable) continue;
    if (d.a > 12) first = true;
    if (d.b > 12) second = true;
    if (d.a != d.b) either ??= line;
  }
  if (first && second) _refuse(StatementProblem.unreadable);
  if (!first && !second && either != null && dayFirst == null) {
    final one = _day(either.date, true), other = _day(either.date, false);
    if (one == null || other == null) _refuse(StatementProblem.unreadable);
    final sample = _numberDate.firstMatch(either.written)![0]!;
    return StatementAskDate(sample, one, other);
  }
  final order = first ? true : (second ? false : dayFirst ?? true);

  final out = <StatementMessage>[];
  final seen = _Seen();
  for (final (i, line) in lines.indexed) {
    final date = _day(line.date, order);
    if (date == null) _refuse(StatementProblem.unreadable);
    // Without a type column that reads on every row, the sign says it.
    final isIncome = single && !typed ? line.amount.paisa > 0 : line.income!;
    final paisa = line.amount.paisa.abs();
    final key = [
      line.reference.isEmpty ? date.toIso8601String() : line.reference,
      line.text,
      isIncome ? 'in' : 'out',
      paisa,
    ].join(' | ');
    final n = seen.next(key);
    out.add(
      _message(
        'CSV',
        n > 1 ? '$key | $n' : key,
        date,
        row: i,
        paisa: paisa,
        income: isIncome,
        mode: 'bank',
        note: line.text,
        // With its day, so a reference a bank uses every month is not taken
        // for the same payment.
        reference: line.reference.isEmpty
            ? ''
            : '${line.reference}@${date.year}-${date.month}-${date.day}'
                  '${n > 1 ? '#$n' : ''}',
      ),
    );
  }
  return StatementRows(StatementKind.csv, out);
}

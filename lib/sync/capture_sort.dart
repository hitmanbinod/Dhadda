import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../models.dart';
import 'sms_banks.dart';
import 'sms_parse.dart';

/// Sorts read messages into ready, check first, moved and left out, without
/// ever offering the same payment twice. Pure Dart.

String _code(String s) =>
    sha256.convert(utf8.encode(s)).toString().substring(0, 32);

/// The id a message is remembered under.
String captureId(String sender, String body, int dateMs) =>
    _code('$sender|$body|${dateMs ~/ 1000}');

/// The id of the row for the charge stated in message [id].
String chargeId(String id) => _code('$id:fee');

int _paisa(double amount) => (amount * 100).round();

/// What Dhadda remembers of a message: codes, never its text.
class CaptureRecord {
  final String id;

  /// Sender and text. Empty on a charge row, which is never a look-alike.
  final String textKey;

  /// Reference, amount and direction; empty without a reference.
  final String refKey;
  final double amount;
  final bool isIncome;
  final int date;

  /// The entry it made; empty when it made none.
  final String txnId;

  /// added | moved | skipped | held; empty until the caller decides.
  final String status;

  const CaptureRecord({
    required this.id,
    required this.textKey,
    required this.refKey,
    required this.amount,
    required this.isIncome,
    required this.date,
    this.txnId = '',
    this.status = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'textKey': textKey,
        'refKey': refKey,
        'amount': amount,
        'isIncome': isIncome,
        'date': date,
        'txnId': txnId,
        'status': status,
      };

  factory CaptureRecord.fromJson(Map<String, dynamic> json) {
    String text(String key) =>
        json[key] is String ? json[key] as String : '';
    return CaptureRecord(
      id: text('id'),
      textKey: text('textKey'),
      refKey: text('refKey'),
      amount:
          json['amount'] is num ? (json['amount'] as num).toDouble() : 0,
      isIncome: json['isIncome'] == true,
      date: json['date'] is num ? (json['date'] as num).toInt() : 0,
      txnId: text('txnId'),
      status: text('status'),
    );
  }

  CaptureRecord copyWith({String? txnId, String? status}) => CaptureRecord(
        id: id,
        textKey: textKey,
        refKey: refKey,
        amount: amount,
        isIncome: isIncome,
        date: date,
        txnId: txnId ?? this.txnId,
        status: status ?? this.status,
      );

  @override
  bool operator ==(Object other) =>
      other is CaptureRecord &&
      other.id == id &&
      other.textKey == textKey &&
      other.refKey == refKey &&
      other.amount == amount &&
      other.isIncome == isIncome &&
      other.date == date &&
      other.txnId == txnId &&
      other.status == status;

  @override
  int get hashCode => Object.hash(
      id, textKey, refKey, amount, isIncome, date, txnId, status);
}

/// Records by id, a later one winning; ones without an id are dropped.
List<CaptureRecord> mergeCaptures(Iterable<CaptureRecord> records) => {
      for (final r in records)
        if (r.id.isNotEmpty) r.id: r
    }.values.toList();

List<CaptureRecord> decodeCaptures(Object? raw) => raw is! List
    ? <CaptureRecord>[]
    : mergeCaptures(
        raw.whereType<Map<String, dynamic>>().map(CaptureRecord.fromJson));

/// Senders whose messages Auto may add by itself: only a bank whose rules have
/// passed on real messages.
const kTrustedSmsBanks = <String>{'SBL_ALERT'};

bool isTrustedSms(SmsCandidate c) =>
    kTrustedSmsBanks.contains(c.sender.trim().toUpperCase());

enum Doubt { duplicate, refund, unclear }

class CaptureRow {
  final SmsCandidate candidate;
  final Doubt? doubt;

  /// Ask whether the other side's account is the owner's own.
  final bool askOwner;

  /// May be added without review.
  final bool trusted;
  final CaptureRecord record;

  const CaptureRow({
    required this.candidate,
    required this.record,
    this.doubt,
    this.askOwner = false,
    this.trusted = false,
  });

  bool get isCharge => candidate.id.endsWith(':fee');
}

/// Own money: one row for both sides when both were seen.
class MovedRow {
  final SmsCandidate? moneyOut;
  final SmsCandidate? moneyIn;
  final List<CaptureRecord> records;

  const MovedRow({this.moneyOut, this.moneyIn, required this.records});
}

class LeftOutRow {
  final LeftOut reason;
  final String sender;
  final String body;
  final DateTime date;

  const LeftOutRow({
    required this.reason,
    required this.sender,
    required this.body,
    required this.date,
  });
}

class CaptureSorted {
  final List<CaptureRow> ready;
  final List<CaptureRow> check;
  final List<MovedRow> moved;
  final List<LeftOutRow> leftOut;

  /// What the owner left out before and can still add. Never waits or pairs.
  final List<CaptureRow> skipped;

  const CaptureSorted({
    required this.ready,
    required this.check,
    required this.moved,
    required this.leftOut,
    this.skipped = const [],
  });

  /// How many rows wait for the owner.
  int waiting(bool auto) =>
      check.length + (auto ? ready.where((r) => !r.trusted).length : 0);
}

/// Whether two printed numbers can be the same one. Either may be masked.
bool sameNumber(String a, String b) {
  String clean(String s) => s
      .replaceAll(RegExp(r'[Xx#•]'), '*')
      .replaceAll(RegExp(r'[^0-9*]'), '');
  final x = clean(a), y = clean(b);
  final length = x.length < y.length ? x.length : y.length;
  var end = 0;
  var unbroken = true;
  for (var i = 0; i < length; i++) {
    final p = x[x.length - 1 - i], q = y[y.length - 1 - i];
    final shown = p != '*' && q != '*';
    if (shown && p != q) return false;
    unbroken = unbroken && shown;
    if (unbroken) end++;
  }
  if (end >= 4) return true;
  // Starts only line up when both are written at full length.
  if (end < 3 || x.length != y.length) return false;
  return x[0] != '*' && x[0] == y[0] && x[1] != '*' && x[1] == y[1];
}

final _accountNumber = RegExp(
  r'(?:a/c|\bac\b|\baccount\b)\s*(?:no\.?)?\s*:?\s*'
  r'([0-9Xx*#]*\d[0-9Xx*#]*)',
  caseSensitive: false,
);

/// The account the message is about, as opposed to the other side's.
String _ownAccount(SmsCandidate c) {
  for (final m in _accountNumber.allMatches(c.body)) {
    final n = m.group(1)!.replaceAll(RegExp(r'[Xx#]'), '*');
    if (n.length >= 2 && n != c.other) return n;
  }
  return '';
}

class _Message {
  final SmsCandidate candidate;
  final int date;
  final CaptureRecord record;

  /// The saved record says held, so the owner has not decided yet.
  final bool held;

  /// The message itself was already dealt with; only its charge is left.
  final bool dropped;

  _Message(this.candidate, this.date, this.record,
      {this.held = false, this.dropped = false});
}

CaptureSorted sortCaptures({
  required List<({SmsReading reading, String sender, String body, int dateMs})>
      messages,
  required Iterable<CaptureRecord> known,
  required Iterable<Txn> entries,
  required List<String> mine,
  required List<String> notMine,
  bool Function(SmsCandidate) trusted = _never,

  /// "Is this yours?" answered for one message that names no number, by
  /// record id.
  Map<String, bool> answers = const {},
}) {
  final records = {for (final r in known) r.id: r};
  final ordered = [...messages]..sort((a, b) => a.dateMs.compareTo(b.dateMs));

  final leftOut = <LeftOutRow>[];
  final live = <_Message>[];
  final feeOnly = <_Message>[];
  final batchIds = <String>{};
  final batchRefs = <String>{};
  final senders = <String, String>{};

  for (final m in ordered) {
    final why = m.reading.leftOut;
    if (why != null) {
      leftOut.add(LeftOutRow(
        reason: why,
        sender: m.sender,
        body: m.body,
        date: DateTime.fromMillisecondsSinceEpoch(m.dateMs),
      ));
    }
    final c = m.reading.candidate;
    // A message not read again still says who sent its record.
    if (c == null && records.isEmpty) continue;
    final id = captureId(m.sender, m.body, m.dateMs);
    senders[id] = m.sender.toLowerCase();
    if (c == null) continue;
    if (!batchIds.add(id)) continue;
    final record = CaptureRecord(
      id: id,
      textKey: _code('${m.sender}|${m.body}'),
      refKey: c.reference.isEmpty
          ? ''
          : _code('${c.reference.toUpperCase()}|${_paisa(c.amount)}|'
              '${c.isIncome ? 'in' : 'out'}'),
      amount: c.amount,
      isIncome: c.isIncome,
      date: m.dateMs,
    );
    final saved = records[id];
    if (saved != null && saved.status != 'held') {
      feeOnly.add(_Message(c, m.dateMs, record, dropped: true));
      continue;
    }
    final ref = record.refKey;
    if (ref.isNotEmpty &&
        (records.values.any((r) => r.id != id && r.refKey == ref) ||
            !batchRefs.add(ref))) {
      continue;
    }
    live.add(_Message(c, m.dateMs, record, held: saved != null));
  }

  bool isMine(String n) => n.isNotEmpty && mine.any((x) => sameNumber(n, x));
  bool isNotMine(String n) =>
      !isMine(n) && n.isNotEmpty && notMine.any((x) => sameNumber(n, x));

  bool movable(SmsCandidate c) =>
      c.kind == MoneyKind.load || c.kind == MoneyKind.transfer;

  // Neither a shop, a refund, cash, a guess, nor someone else's account.
  bool canPair(SmsCandidate c) {
    if (!c.clear || isNotMine(c.other)) return false;
    if (movable(c)) return true;
    return c.kind == MoneyKind.payment &&
        c.merchant.isEmpty &&
        !RegExp(r'\b(?:salary|interest|dividend|qr)\b', caseSensitive: false)
            .hasMatch(c.body);
  }

  bool pairs(_Message out, _Message into) {
    final a = out.candidate, b = into.candidate;
    if (!movable(a) && !movable(b)) return false;
    if (answers[out.record.id] == false || answers[into.record.id] == false) {
      return false;
    }
    final diff = _paisa(a.amount) - _paisa(b.amount);
    if (diff != 0 &&
        !(diff > 0 &&
            (diff == _paisa(a.charge) || diff == _paisa(b.charge)))) {
      return false;
    }
    if ((out.date - into.date).abs() > const Duration(hours: 2).inMilliseconds) {
      return false;
    }
    if (a.sender.toLowerCase() != b.sender.toLowerCase()) return true;
    final x = _ownAccount(a), y = _ownAccount(b);
    return x.isNotEmpty && y.isNotEmpty && x != y;
  }

  final outs = [
    for (final m in live)
      if (!m.candidate.isIncome && canPair(m.candidate)) m
  ];
  final ins = [
    for (final m in live)
      if (m.candidate.isIncome && canPair(m.candidate)) m
  ];
  final partner = <_Message, _Message>{};
  for (final out in outs) {
    final found = ins.where((i) => pairs(out, i)).toList();
    if (found.length != 1) continue;
    final into = found.single;
    if (outs.where((o) => pairs(o, into)).length != 1) continue;
    partner[out] = into;
    partner[into] = out;
  }

  // Entries made from a message are compared through its record.
  final linked = {
    for (final r in records.values)
      if (r.txnId.isNotEmpty) r.txnId
  };
  final loose = [
    for (final e in entries)
      if (!linked.contains(e.id)) e
  ];
  final earlier = <_Message>[];
  const day = 24 * 60 * 60 * 1000;
  const soon = 10 * 60 * 1000;

  bool looksAlike(_Message m, CaptureRecord other, String? otherSender) {
    final mine = m.record;
    if (other.id == mine.id || other.textKey.isEmpty) return false;
    if (other.textKey == mine.textKey) return true;
    // Loading a wallet and then paying the same sum from it are two things.
    if (other.status == 'moved') return false;
    if (_paisa(other.amount) != _paisa(mine.amount) ||
        other.isIncome != mine.isIncome) {
      return false;
    }
    final a = mine.refKey, b = other.refKey;
    if (a.isNotEmpty && b.isNotEmpty && a != b) return false;
    final window = a.isEmpty &&
            b.isEmpty &&
            otherSender == m.candidate.sender.toLowerCase()
        ? soon
        : day;
    return (other.date - mine.date).abs() <= window;
  }

  bool typedAlready(_Message m) => loose.any((e) =>
      _paisa(e.amount) == _paisa(m.record.amount) &&
      (e.type == 'income') == m.record.isIncome &&
      (e.date - m.date).abs() <= day);

  bool duplicate(_Message m) =>
      records.values.any((r) => looksAlike(m, r, senders[r.id])) ||
      earlier.any((e) =>
          looksAlike(m, e.record, e.candidate.sender.toLowerCase())) ||
      typedAlready(m);

  /// For one left out before: only a twin that made an entry counts.
  bool hasEntry(_Message m) =>
      records.values.any(
          (r) => r.txnId.isNotEmpty && looksAlike(m, r, senders[r.id])) ||
      typedAlready(m);

  final ready = <CaptureRow>[];
  final check = <CaptureRow>[];
  final moved = <MovedRow>[];
  final skipped = <CaptureRow>[];

  // Unless the same payment made an entry under another message meanwhile.
  void offerAgain(CaptureRow row) {
    final ref = row.record.refKey;
    if (ref.isNotEmpty &&
        records.values.any((r) => r.txnId.isNotEmpty && r.refKey == ref)) {
      return;
    }
    skipped.add(row);
  }

  void addCharge(_Message m, Doubt? doubt) {
    final c = m.candidate;
    if (c.charge <= 0) return;
    final id = chargeId(m.record.id);
    final saved = records[id];
    final left = saved?.status == 'skipped';
    if (saved != null && saved.status != 'held' && !left) return;
    if (m.dropped && saved == null) return;
    final row = CaptureRow(
      candidate: SmsCandidate(
        id: '${c.id}:fee',
        sender: c.sender,
        body: c.body,
        date: c.date,
        amount: c.charge,
        isIncome: false,
        merchant: '',
        mode: c.mode,
        note: kBankCharge,
      ),
      record: CaptureRecord(
        id: id,
        textKey: '',
        refKey: '',
        amount: c.charge,
        isIncome: false,
        date: m.date,
      ),
      doubt: doubt,
      trusted: doubt == null && saved == null && !m.held && trusted(c),
    );
    if (left) {
      offerAgain(CaptureRow(candidate: row.candidate, record: row.record));
    } else {
      (doubt == null ? ready : check).add(row);
    }
  }

  final all = [...live, ...feeOnly]..sort((a, b) => a.date.compareTo(b.date));
  for (final m in all) {
    if (m.dropped) {
      if (records[m.record.id]?.status == 'skipped') {
        offerAgain(CaptureRow(
          candidate: m.candidate,
          record: m.record,
          doubt: hasEntry(m) ? Doubt.duplicate : null,
        ));
      }
      addCharge(m, null);
      continue;
    }
    final c = m.candidate;
    final other = partner[m];
    final answer = answers[m.record.id];
    final own = c.kind == MoneyKind.cash ||
        (movable(c) && (answer ?? (c.own || isMine(c.other))));
    if (other != null || own) {
      // The pair's row is made when its first side comes up.
      if (other == null) {
        moved.add(MovedRow(
          moneyOut: c.isIncome ? null : c,
          moneyIn: c.isIncome ? c : null,
          records: [m.record],
        ));
      } else if (!earlier.contains(other)) {
        final out = c.isIncome ? other : m;
        final into = c.isIncome ? m : other;
        moved.add(MovedRow(
          moneyOut: out.candidate,
          moneyIn: into.candidate,
          records: [out.record, into.record],
        ));
      }
      addCharge(m, null);
      earlier.add(m);
      continue;
    }

    Doubt? doubt;
    var ask = false;
    if (c.kind == MoneyKind.refund) {
      doubt = Doubt.refund;
    } else if (!c.clear) {
      doubt = Doubt.unclear;
    } else if (answer == null &&
        movable(c) &&
        (c.other.isEmpty
            ? c.ask || c.kind == MoneyKind.load
            : !isMine(c.other) && !isNotMine(c.other))) {
      ask = true;
    } else if (duplicate(m)) {
      doubt = Doubt.duplicate;
    }
    final held = doubt != null || ask;
    (held ? check : ready).add(CaptureRow(
      candidate: c,
      record: m.record,
      doubt: doubt,
      askOwner: ask,
      trusted: !held && !m.held && trusted(c),
    ));
    // A charge is only as sure as the amount it came with.
    addCharge(
        m, doubt == Doubt.duplicate || doubt == Doubt.unclear ? doubt : null);
    earlier.add(m);
  }

  return CaptureSorted(
    ready: ready,
    check: check,
    moved: moved,
    leftOut: leftOut,
    skipped: skipped,
  );
}

bool _never(SmsCandidate _) => false;

// What a row is called.

/// A transfer that names nobody.
const kBankTransfer = 'Bank transfer';

/// Money in is named after the sender alone: its sign says the direction.
String captureTitle(CaptureRow row) {
  if (row.isCharge) return kBankCharge;
  final c = row.candidate;
  return c.isIncome && c.merchant.isNotEmpty ? c.merchant : _title(c);
}

String _title(SmsCandidate c) {
  if (c.merchant.isNotEmpty) {
    return c.isIncome ? 'From ${c.merchant}' : c.merchant;
  }
  if (c.note.isNotEmpty) return c.note;
  return c.kind == MoneyKind.transfer ? kBankTransfer : senderTitle(c.sender);
}

final _alertEnd = RegExp(r'[\s_\-]*alerts?$', caseSensitive: false);
final _senderJoins = RegExp(r'[\s_]+');

/// A sender id as a name: "SBL_Alert" is Siddhartha Bank, "NMB_ALERT" is NMB.
String senderTitle(String sender) {
  final bank = bankName(sender);
  if (bank.isNotEmpty) return bank;
  final name = sender
      .replaceFirst(_alertEnd, '')
      .replaceAll(_senderJoins, ' ')
      .trim();
  return name.isEmpty ? sender : name;
}

/// The title of a row asking whose the other account is.
String askTitle(SmsCandidate c) {
  final side = c.isIncome ? 'From' : 'To';
  if (c.other.isNotEmpty) return '$side ${c.other.replaceAll('*', '•')}';
  if (c.otherName.isNotEmpty) return '$side ${c.otherName}';
  if (c.kind == MoneyKind.load) return 'Wallet load';
  return c.merchant.isEmpty ? kBankTransfer : _title(c);
}

String _place(SmsCandidate c) {
  if (c.mode != 'ewallet') return 'Bank';
  final sender = c.sender.toLowerCase();
  if (sender.contains('esewa')) return 'eSewa';
  if (sender.contains('khalti')) return 'Khalti';
  if (sender.contains('ime')) return 'IME Pay';
  return 'Wallet';
}

String moveTitle(MovedRow move) {
  final out = move.moneyOut, into = move.moneyIn;
  final c = (out ?? into)!;
  if (c.kind == MoneyKind.cash) return 'Cash from ATM';
  if (out != null && into != null) {
    return '${_place(out)} to ${_place(into)}';
  }
  if (c.otherName.isNotEmpty) {
    return c.isIncome
        ? '${c.otherName} to ${_place(c)}'
        : '${_place(c)} to ${c.otherName}';
  }
  if (c.other.isEmpty && c.kind == MoneyKind.load && c.isIncome) {
    return 'Bank to ${_place(c)}';
  }
  return askTitle(c);
}

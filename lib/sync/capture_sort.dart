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

  /// Spent or received still has to be asked.
  bool get askWay => candidate.askWay;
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

  /// The payment app's name; empty for an SMS.
  final String source;

  const LeftOutRow({
    required this.reason,
    required this.sender,
    required this.body,
    required this.date,
    this.source = '',
  });
}

class CaptureSorted {
  final List<CaptureRow> ready;
  final List<CaptureRow> check;
  final List<MovedRow> moved;
  final List<LeftOutRow> leftOut;

  /// What the owner left out before and can still add. Never waits or pairs.
  final List<CaptureRow> skipped;

  /// Rows of a file dealt with before; not counted for SMS.
  final int already;

  const CaptureSorted({
    required this.ready,
    required this.check,
    required this.moved,
    required this.leftOut,
    this.skipped = const [],
    this.already = 0,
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

/// The account a message is about, as opposed to the [other] side's.
String ownAccountIn(String body, {String other = ''}) {
  for (final m in _accountNumber.allMatches(body)) {
    final n = m.group(1)!.replaceAll(RegExp(r'[Xx#]'), '*');
    if (n.length >= 2 && n != other) return n;
  }
  return '';
}

String _ownAccount(SmsCandidate c) => ownAccountIn(c.body, other: c.other);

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

  /// A payment app's notification.
  bool get app => candidate.source.isNotEmpty;
}

/// SMS come before app payments whatever their times, so of one payment told
/// twice the app's is the one asked about.
int _smsFirst(bool appA, int a, bool appB, int b) =>
    appA == appB ? a.compareTo(b) : (appA ? 1 : -1);

CaptureSorted sortCaptures({
  required List<({SmsReading reading, String sender, String body, int dateMs})>
      messages,
  required Iterable<CaptureRecord> known,
  required Iterable<Txn> entries,
  required List<String> mine,
  required List<String> notMine,
  bool Function(SmsCandidate) trusted = _never,

  /// "Is this yours?" answered for one message that names no number, by
  /// record id; null is "Not sure", which leaves it out.
  Map<String, bool?> answers = const {},

  /// "Spent or received?" by record id: true is received, false spent, null
  /// "Not sure", which leaves it out.
  Map<String, bool?> ways = const {},

  /// The messages are the rows of one statement: each is its own payment, so
  /// they are never taken for one another.
  bool file = false,
}) {
  final records = {for (final r in known) r.id: r};
  bool fromApp(SmsReading r) =>
      (r.candidate?.source ?? r.source).isNotEmpty;
  final ordered = [...messages]..sort((a, b) =>
      _smsFirst(fromApp(a.reading), a.dateMs, fromApp(b.reading), b.dateMs));

  final leftOut = <LeftOutRow>[];
  final live = <_Message>[];
  final feeOnly = <_Message>[];
  final batchIds = <String>{};
  final batchRefs = <String>{};
  final senders = <String, String>{};
  var already = 0;

  // Looked up once per message, so a long statement stays quick.
  final refOwners = <String, Set<String>>{};
  for (final r in records.values) {
    if (r.refKey.isNotEmpty) (refOwners[r.refKey] ??= {}).add(r.id);
  }

  for (final m in ordered) {
    final why = m.reading.leftOut;
    if (why != null) {
      leftOut.add(LeftOutRow(
        reason: why,
        sender: m.sender,
        body: m.body,
        date: DateTime.fromMillisecondsSinceEpoch(m.dateMs),
        source: m.reading.source,
      ));
    }
    var c = m.reading.candidate;
    // A message not read again still says who sent its record.
    if (c == null && records.isEmpty) continue;
    final id = captureId(m.sender, m.body, m.dateMs);
    senders[id] = m.sender.toLowerCase();
    if (c == null) continue;
    if (!batchIds.add(id)) continue;
    // An answer comes first, so everything below goes by the direction.
    final way = ways[id];
    if (c.askWay && way != null) c = c.answered(way);
    final record = CaptureRecord(
      id: id,
      // An app says the same words for every payment of a sum, so its time
      // is part of them.
      textKey: c.source.isEmpty
          ? _code('${m.sender}|${m.body}')
          : _code('${m.sender}|${m.body}|${m.dateMs ~/ 1000}'),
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
      // One left out before is offered again, so it is not "already added".
      if (saved.status != 'skipped') already++;
      feeOnly.add(_Message(c, m.dateMs, record, dropped: true));
      continue;
    }
    final ref = record.refKey;
    if (ref.isNotEmpty &&
        ((refOwners[ref]?.any((other) => other != id) ?? false) ||
            !batchRefs.add(ref))) {
      already++;
      continue;
    }
    live.add(_Message(c, m.dateMs, record, held: saved != null));
  }
  // Pairing searches them by time.
  live.sort((a, b) => a.date.compareTo(b.date));
  leftOut.sort((a, b) => a.date.compareTo(b.date));

  // Banks known by name are kept in the same lists as numbers; a name is
  // never compared with a number.
  final named = RegExp(r'\p{L}{2}', unicode: true);
  List<String> numbers(List<String> list) => [
        for (final x in list)
          if (!named.hasMatch(x)) x
      ];
  Set<String> names(List<String> list) => {
        for (final x in list)
          if (named.hasMatch(x)) x.toLowerCase()
      };
  final myNumbers = numbers(mine), otherNumbers = numbers(notMine);
  final myBanks = names(mine), otherBanks = names(notMine);

  bool isMine(String n) =>
      n.isNotEmpty && myNumbers.any((x) => sameNumber(n, x));
  bool isNotMine(String n) =>
      !isMine(n) &&
      n.isNotEmpty &&
      otherNumbers.any((x) => sameNumber(n, x));
  bool myBank(SmsCandidate c) =>
      c.otherBank.isNotEmpty && myBanks.contains(c.otherBank.toLowerCase());
  bool otherBank(SmsCandidate c) =>
      c.otherBank.isNotEmpty &&
      !myBank(c) &&
      otherBanks.contains(c.otherBank.toLowerCase());

  bool movable(SmsCandidate c) =>
      c.kind == MoneyKind.load || c.kind == MoneyKind.transfer;

  // Neither a shop, a refund, cash, a guess, nor someone else's account.
  bool canPair(SmsCandidate c) {
    if (!c.clear || isNotMine(c.other) || otherBank(c)) return false;
    if (movable(c)) return true;
    // An app's payment often names nobody and is still a payment.
    return c.source.isEmpty &&
        c.kind == MoneyKind.payment &&
        c.merchant.isEmpty &&
        !RegExp(r'\b(?:salary|interest|dividend|qr)\b', caseSensitive: false)
            .hasMatch(c.body);
  }

  bool pairs(_Message out, _Message into) {
    // One statement is one account: its rows are never two sides of a move.
    if (file) return false;
    final a = out.candidate, b = into.candidate;
    if (!movable(a) && !movable(b)) return false;
    // "No" and "Not sure" are never paired behind the owner's back.
    for (final id in [out.record.id, into.record.id]) {
      if (answers.containsKey(id) && answers[id] != true) return false;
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
  // Only sides whose amounts can meet are compared: the same sum, or one
  // higher by the charge of either.
  Map<int, List<_Message>> byAmount(Iterable<_Message> list,
      [int Function(SmsCandidate)? amount]) {
    final at = <int, List<_Message>>{};
    for (final m in list) {
      final key = amount == null
          ? _paisa(m.candidate.amount)
          : amount(m.candidate);
      (at[key] ??= []).add(m);
    }
    return at;
  }

  final inAt = byAmount(ins), outAt = byAmount(outs);
  final inWithCharge = byAmount(
    ins.where((m) => m.candidate.charge > 0),
    (c) => _paisa(c.amount) + _paisa(c.charge),
  );
  final outLessCharge = byAmount(
    outs.where((m) => m.candidate.charge > 0),
    (c) => _paisa(c.amount) - _paisa(c.charge),
  );
  const window = 2 * 60 * 60 * 1000;

  /// Those of [sorted] (oldest first) within [window] of [date] that pair.
  void collect(List<_Message>? sorted, int date, Set<_Message> into,
      bool Function(_Message) matches) {
    if (sorted == null) return;
    var low = 0, high = sorted.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (sorted[mid].date < date - window) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    for (var i = low; i < sorted.length; i++) {
      // Two are enough to know there is no single partner.
      if (sorted[i].date > date + window ||
          into.where((m) => !m.app).length > 1) {
        break;
      }
      if (matches(sorted[i])) into.add(sorted[i]);
    }
  }

  /// A bank's SMS and its app may both tell one side: the SMS is the side.
  Set<_Message> preferSms(Set<_Message> found) {
    final sms = {
      for (final m in found)
        if (!m.app) m
    };
    return sms.isEmpty ? found : sms;
  }

  Set<_Message> insFor(_Message out) {
    final c = out.candidate;
    final found = <_Message>{};
    bool ok(_Message i) => pairs(out, i);
    collect(inAt[_paisa(c.amount)], out.date, found, ok);
    collect(inWithCharge[_paisa(c.amount)], out.date, found, ok);
    if (c.charge > 0) {
      collect(inAt[_paisa(c.amount) - _paisa(c.charge)], out.date, found, ok);
    }
    return preferSms(found);
  }

  Set<_Message> outsFor(_Message into) {
    final c = into.candidate;
    final found = <_Message>{};
    bool ok(_Message o) => pairs(o, into);
    collect(outAt[_paisa(c.amount)], into.date, found, ok);
    collect(outLessCharge[_paisa(c.amount)], into.date, found, ok);
    if (c.charge > 0) {
      collect(outAt[_paisa(c.amount) + _paisa(c.charge)], into.date, found, ok);
    }
    return preferSms(found);
  }

  final partner = <_Message, _Message>{};
  for (final out in outs) {
    final found = insFor(out);
    if (found.length != 1) continue;
    final into = found.single;
    if (outsFor(into).length != 1) continue;
    partner[out] = into;
    partner[into] = out;
  }

  // Entries made from a message are compared through its record.
  final linked = {
    for (final r in records.values)
      if (r.txnId.isNotEmpty) r.txnId
  };
  final loose = <(int, bool), List<int>>{};
  for (final e in entries) {
    if (linked.contains(e.id)) continue;
    (loose[(_paisa(e.amount), e.type == 'income')] ??= []).add(e.date);
  }
  // A record can look like a message by its text, or by amount and direction.
  final byText = <String, List<CaptureRecord>>{};
  final bySum = <(int, bool), List<CaptureRecord>>{};
  for (final r in records.values) {
    // The statement's own rows are told apart by the file itself.
    if (file && senders.containsKey(r.id)) continue;
    (byText[r.textKey] ??= []).add(r);
    (bySum[(_paisa(r.amount), r.isIncome)] ??= []).add(r);
  }
  for (final list in bySum.values) {
    list.sort((a, b) => a.date.compareTo(b.date));
  }
  const day = 24 * 60 * 60 * 1000;
  const soon = 10 * 60 * 1000;

  /// The same text at any time, or the same sum within a day.
  Iterable<CaptureRecord> twins(CaptureRecord r) sync* {
    yield* byText[r.textKey] ?? const <CaptureRecord>[];
    final list = bySum[(_paisa(r.amount), r.isIncome)];
    if (list == null) return;
    var low = 0, high = list.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (list[mid].date < r.date - day) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    for (var i = low; i < list.length && list[i].date <= r.date + day; i++) {
      yield list[i];
    }
  }

  final earlier = <_Message>{};
  final earlierByText = <String, List<_Message>>{};
  final earlierBySum = <(int, bool), List<_Message>>{};
  void seen(_Message m) {
    if (!earlier.add(m) || file) return;
    final r = m.record;
    (earlierByText[r.textKey] ??= []).add(m);
    (earlierBySum[(_paisa(r.amount), r.isIncome)] ??= []).add(m);
  }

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

  bool typedAlready(_Message m) =>
      loose[(_paisa(m.record.amount), m.record.isIncome)]
          ?.any((date) => (date - m.date).abs() <= day) ??
      false;

  bool seenBefore(_Message m, List<_Message>? list) =>
      list?.any((e) =>
          looksAlike(m, e.record, e.candidate.sender.toLowerCase())) ??
      false;

  bool duplicate(_Message m) =>
      twins(m.record).any((r) => looksAlike(m, r, senders[r.id])) ||
      seenBefore(m, earlierByText[m.record.textKey]) ||
      seenBefore(m,
          earlierBySum[(_paisa(m.record.amount), m.record.isIncome)]) ||
      typedAlready(m);

  /// For one left out before: only a twin that made an entry counts.
  bool hasEntry(_Message m) =>
      twins(m.record).any(
          (r) => r.txnId.isNotEmpty && looksAlike(m, r, senders[r.id])) ||
      typedAlready(m);

  final entered = {
    for (final r in records.values)
      if (r.txnId.isNotEmpty && r.refKey.isNotEmpty) r.refKey
  };

  final ready = <CaptureRow>[];
  final check = <CaptureRow>[];
  final moved = <MovedRow>[];
  final skipped = <CaptureRow>[];

  // An app's payment is never added by itself.
  bool mayAuto(SmsCandidate c) => c.source.isEmpty && trusted(c);

  // Unless the same payment made an entry under another message meanwhile.
  void offerAgain(CaptureRow row) {
    if (entered.contains(row.record.refKey)) return;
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
        source: c.source,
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
      trusted: doubt == null && saved == null && !m.held && mayAuto(c),
    );
    if (left) {
      offerAgain(CaptureRow(candidate: row.candidate, record: row.record));
    } else {
      (doubt == null ? ready : check).add(row);
    }
  }

  final all = [...live, ...feeOnly]
    ..sort((a, b) => _smsFirst(a.app, a.date, b.app, b.date));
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
    if (c.askWay) {
      final row = CaptureRow(candidate: c, record: m.record);
      // Still here with an answer means "Not sure".
      ways.containsKey(m.record.id) ? offerAgain(row) : check.add(row);
      continue;
    }
    final other = partner[m];
    final answer = answers[m.record.id];
    if (other == null && answer == null && answers.containsKey(m.record.id)) {
      offerAgain(CaptureRow(candidate: c, record: m.record));
      addCharge(m, null);
      seen(m);
      continue;
    }
    final own = c.kind == MoneyKind.cash ||
        (movable(c) && (answer ?? (c.own || isMine(c.other) || myBank(c))));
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
      seen(m);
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
        (c.otherBank.isNotEmpty
            ? !myBank(c) && !otherBank(c)
            : c.other.isEmpty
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
      trusted: !held && !m.held && mayAuto(c),
    ));
    // A charge is only as sure as the amount it came with.
    addCharge(
        m, doubt == Doubt.duplicate || doubt == Doubt.unclear ? doubt : null);
    seen(m);
  }

  return CaptureSorted(
    ready: ready,
    check: check,
    moved: moved,
    leftOut: leftOut,
    skipped: skipped,
    already: file ? already : 0,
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
  if (c.kind == MoneyKind.transfer) return kBankTransfer;
  return c.source.isEmpty ? senderTitle(c.sender) : '${c.source} payment';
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
  if (c.source.isNotEmpty) return c.source;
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

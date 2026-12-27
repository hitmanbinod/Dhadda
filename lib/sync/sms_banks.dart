import 'sms_parse.dart';

/// Readers for banks whose exact wording is known. A new bank is one more
/// entry in [_banks]; anything that does not fit goes to the general reader.

/// What one kind of narration says.
typedef _Told = ({
  String merchant,
  String note,
  String reference,
  MoneyKind kind,
  String other,
  String otherName,
  bool own,
  bool ask,
});

_Told _told({
  String merchant = '',
  String note = '',
  String reference = '',
  MoneyKind kind = MoneyKind.transfer,
  String other = '',
  String otherName = '',
  bool own = false,
  bool ask = false,
}) => (
  merchant: merchant,
  note: note,
  reference: reference,
  kind: kind,
  other: other,
  otherName: otherName,
  own: own,
  ask: ask,
);

typedef _Line = ({String text, bool isIncome, String greeted});

/// [read] may still give null to leave a narration to the general reader.
typedef _Narration = ({RegExp shape, _Told? Function(RegExpMatch, _Line) read});

typedef _Bank = ({
  String name,
  RegExp sender,
  RegExp signature,

  /// Groups: greeted, amount, verb, narration.
  RegExp message,
  String moneyIn,
  List<_Narration> narrations,
});

final _banks = <_Bank>[
  (
    name: 'Siddhartha Bank',
    sender: RegExp(r'^sbl', caseSensitive: false),
    signature: RegExp(r'\s*Siddhartha Bank(?: Ltd\.?| Limited)?\s*$'),
    message: RegExp(
      r'^\s*Dear ([^,]+), AC [0-9#*Xx]+, NPR ([\d,]+(?:\.\d+)?) '
      r'(withdrawn|deposited) on \S+ \S+ for (.*)$',
      dotAll: true,
    ),
    moneyIn: 'deposited',
    narrations: _siddhartha,
  ),
];

_Narration _n(String shape, _Told? Function(RegExpMatch, _Line) read) =>
    (shape: RegExp(shape), read: read);

final _siddhartha = <_Narration>[
  _n(r'^(?:Fund Transfer @|Asba Charge\b)', (m, line) => _bankCharge),
  // "merchant - remark": a merchant may hold " - " itself, so the last one.
  _n(r'^QR Payment to (.*)$', (m, line) {
    final rest = m[1]!;
    final cut = rest.lastIndexOf(' - ');
    final open = cut < 0 && rest.endsWith(' -');
    return _told(
      kind: MoneyKind.payment,
      merchant: tidyName(
        cut >= 0
            ? rest.substring(0, cut)
            : open
            ? rest.substring(0, rest.length - 2)
            : rest,
      ),
      note: cut < 0 ? '' : _remark(rest.substring(cut + 3)),
    );
  }),
  // eSewa pays the bank through this; confirmed to be the owner's own money.
  _n(r'^Fund Trf frm NABIL BANK LTD ?- ?LAW\b', (m, line) {
    return _told(kind: MoneyKind.load, otherName: 'eSewa', own: true);
  }),
  _n(r'^Fund Trf (?:to|frm) NABIL BANK LTD ?\((?:ESEW|ESE|ES|E)?-?(.*)$', (
    m,
    line,
  ) {
    final rest = m[1]!.trim();
    if (!line.isIncome && RegExp('^[A-Za-z]').hasMatch(rest)) {
      return _told(
        kind: MoneyKind.payment,
        merchant: 'eSewa',
        note: rest.startsWith('Util') ? 'Utility payment' : _remark(rest),
      );
    }
    return _told(
      kind: MoneyKind.load,
      other: _phone(rest),
      otherName: 'eSewa',
    );
  }),
  _n(r'^Fund Trf to IME KHALTI[^\-]*-?(.*)$', (m, line) {
    return _told(
      kind: MoneyKind.load,
      other: _phone(m[1]!),
      otherName: 'Khalti',
    );
  }),
  _n(r'^Fund Trf frm IME KHALTI[^\-]*-?(.*)$', (m, line) {
    return _told(
      kind: MoneyKind.load,
      otherName: 'Khalti',
      own: true,
      note: _remark(m[1]!),
    );
  }),
  _n(r'^Fund Trf (?:to|frm) A/C PAYABLE KHALTI', (m, line) {
    return _told(kind: MoneyKind.payment, merchant: 'Khalti');
  }),
  // Another bank, with nobody named.
  _n(r'^Fund Trf (?:to|frm) A/C PAYABLE(?: [A-Z]+(?: ?\([^\-)]*)?-?(.*))?', (
    m,
    line,
  ) {
    final rest = (m[1] ?? '').split(',').first;
    // "FON:IBFT:123" is the bank's own code, not something typed.
    final code = RegExp(r'^[A-Z]+:').hasMatch(rest);
    return _told(note: code ? '' : _remark(rest), ask: true);
  }),
  _n(r'^Fund Trf (?:to|frm) (.*)$', (m, line) => _person(m[1]!)),
  _n(r'^cIPS/(.*)$', (m, line) {
    final greeted = line.greeted.toUpperCase();
    for (final part in m[1]!.split('/')) {
      final name = part.trim();
      if (name.isEmpty || !RegExp('[A-Za-z]').hasMatch(name)) continue;
      final first = name.split(' ').first.toUpperCase();
      // The last part may be cut off inside the greeted name.
      if (first == greeted.split(' ').first ||
          (name.length > 1 && greeted.startsWith(name.toUpperCase()))) {
        continue;
      }
      return _told(merchant: tidyName(name));
    }
    return _told(ask: true);
  }),
  // "BANK /Name/MOB_..._XP-123/CODE". A reference counts only when whole.
  _n(r'^[A-Z][A-Z .&]*(?: /|/(?=[^/]+/MOB))([^/]+)(?:/(.*))?$', (m, line) {
    return _told(
      merchant: tidyName(m[1]!),
      reference: RegExp(r'XP-(\d+)/').firstMatch(m[2] ?? '')?[1] ?? '',
    );
  }),
];

final _bankCharge = _told(kind: MoneyKind.payment, note: kBankCharge);

/// "NAME-remark". A hyphen inside a business name ("SAI-KRIPA ...-rice") is
/// passed over.
_Told _person(String rest) {
  var cut = rest.indexOf('-');
  while (cut >= 0) {
    final next = rest.indexOf('-', cut + 1);
    if (next < 0 || rest.substring(0, cut).trim().contains(' ')) break;
    if (!RegExp(r'^[A-Z &.]+$').hasMatch(rest.substring(cut + 1, next))) break;
    cut = next;
  }
  final who = (cut < 0 ? rest : rest.substring(0, cut)).trim();
  final note = cut < 0 ? '' : _remark(rest.substring(cut + 1));
  if (RegExp(r'^[\d*#Xx]{4,}$').hasMatch(who)) {
    return _told(other: who.replaceAll(RegExp('[Xx#]'), '*'), note: note);
  }
  // A bank's name is nobody.
  if (who.isEmpty || RegExp(r'\bBANK\b').hasMatch(who.toUpperCase())) {
    return _told(note: note, ask: true);
  }
  return _told(merchant: tidyName(who), note: note);
}

/// A mobile number only when all ten digits are there.
String _phone(String s) =>
    RegExp(r'(?<!\d)9[678]\d{8}(?!\d)').firstMatch(s)?[0] ?? '';

final _spaces = RegExp(r'\s+');

/// What the owner typed, whole, as typed.
String _remark(String s) => s
    .replaceAll(_spaces, ' ')
    .trim()
    .replaceFirst(RegExp(r'[\s,\-/:]+$'), '');

final _suffix = RegExp(
  r'\b(?:p\.\s?ltd|pvt|ltd|limited)\b\.?',
  caseSensitive: false,
);
final _wordStart = RegExp(r'(^|[.\-(/&])([a-z])');

/// A name in capitals is put in title case; any other is left as written.
/// Company endings are dropped.
String tidyName(String raw) {
  final s = _remark(raw.replaceAll(_suffix, ' '));
  if (s != s.toUpperCase()) return s;
  final words = s.split(' ');
  // A lone short word is likely initials: NEA, KFC.
  if (words.length == 1 && s.length <= 3) return s;
  return [
    for (final (i, w) in words.indexed)
      i > 0 && (w == 'AND' || w == 'OF')
          ? w.toLowerCase()
          : w.toLowerCase().replaceAllMapped(
              _wordStart,
              (m) => '${m[1]}${m[2]!.toUpperCase()}',
            ),
  ].join(' ');
}

/// The bank a sender id belongs to; empty when it is not in [_banks].
String bankName(String sender) => [
  for (final bank in _banks)
    if (bank.sender.hasMatch(sender)) bank.name,
].firstOrNull ?? '';

/// Null when the message is not in a known bank's exact wording.
SmsCandidate? readBankSms({
  required String id,
  required String sender,
  required String body,
  required int dateMs,
}) {
  for (final bank in _banks) {
    if (!bank.sender.hasMatch(sender) && !bank.signature.hasMatch(body)) {
      continue;
    }
    final m = bank.message.firstMatch(body.replaceFirst(bank.signature, ''));
    if (m == null) continue;
    final amount = double.tryParse(m[2]!.replaceAll(',', ''));
    if (amount == null || amount <= 0) continue;
    final text = m[4]!.replaceAll(_spaces, ' ').trim();
    final line = (
      text: text,
      isIncome: m[3] == bank.moneyIn,
      greeted: m[1]!.trim(),
    );
    for (final narration in bank.narrations) {
      final shape = narration.shape.firstMatch(text);
      if (shape == null) continue;
      final told = narration.read(shape, line);
      if (told == null) continue;
      return SmsCandidate(
        id: id,
        sender: sender,
        body: body,
        date: DateTime.fromMillisecondsSinceEpoch(dateMs),
        amount: amount,
        isIncome: line.isIncome,
        merchant: told.merchant,
        mode: 'bank',
        note: told.note,
        reference: told.reference,
        kind: told.kind,
        other: told.other,
        otherName: told.otherName,
        own: told.own,
        ask: told.ask,
      );
    }
  }
  return null;
}

/// The narration of a known bank's message the table has no entry for; empty
/// for any other message.
String bankNarration(String sender, String body) {
  for (final bank in _banks) {
    if (!bank.sender.hasMatch(sender) && !bank.signature.hasMatch(body)) {
      continue;
    }
    final m = bank.message.firstMatch(body.replaceFirst(bank.signature, ''));
    if (m != null) return _remark(m[4]!);
  }
  return '';
}

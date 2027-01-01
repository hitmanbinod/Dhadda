import 'sms_banks.dart';

/// Note on the row made for a bank's charge.
const kBankCharge = 'Bank charge';

/// Reads bank / wallet transaction SMS. Pure Dart, fully unit-tested.

/// Why a message about money made no entry.
/// notCompleted comes only from a statement.
enum LeftOut { code, failed, offer, request, otherCurrency, notCompleted }

/// cash = ATM / cash withdrawal; load = bank <-> wallet;
/// transfer = to / from an account or person.
enum MoneyKind { payment, refund, cash, load, transfer }

class SmsCandidate {
  final String id;
  final String sender;
  final String body;
  final DateTime date;
  final double amount;
  final bool isIncome;
  final String merchant;
  final String mode; // bank | ewallet | cash

  /// The bank's remarks, cleaned.
  final String note;
  final String reference;

  /// A charge stated on top of [amount]; 0 when none.
  final double charge;
  final MoneyKind kind;

  /// The other side's number as printed, digits and '*' only.
  final String other;

  /// The institution on the other side, when named.
  final String otherName;

  /// A bank a statement only names, with no number; asked once by name.
  final String otherBank;

  /// The category and payment method a file names; empty to guess them.
  final String category;
  final String account;

  /// False when the direction or amount had to be guessed.
  final bool clear;

  /// The wording itself says both sides are the owner's.
  final bool own;

  /// A transfer naming nobody: whose the other account is has to be asked.
  final bool ask;

  /// The payment app's name; empty for an SMS.
  final String source;

  /// Spent or received is not known and has to be asked.
  final bool askWay;

  /// Also two different sums, so an answer to [askWay] leaves it unclear.
  final bool twoSums;

  const SmsCandidate({
    required this.id,
    required this.sender,
    required this.body,
    required this.date,
    required this.amount,
    required this.isIncome,
    required this.merchant,
    required this.mode,
    this.note = '',
    this.reference = '',
    this.charge = 0,
    this.kind = MoneyKind.payment,
    this.other = '',
    this.otherName = '',
    this.clear = true,
    this.own = false,
    this.ask = false,
    this.otherBank = '',
    this.category = '',
    this.account = '',
    this.source = '',
    this.askWay = false,
    this.twoSums = false,
  });

  /// With the direction the owner gave.
  SmsCandidate answered(bool income) => SmsCandidate(
    id: id,
    sender: sender,
    body: body,
    date: date,
    amount: amount,
    isIncome: income,
    merchant: merchant,
    mode: mode,
    note: note,
    reference: reference,
    charge: charge,
    kind: kind,
    other: other,
    otherName: otherName,
    otherBank: otherBank,
    category: category,
    account: account,
    clear: !twoSums,
    own: own,
    ask: ask,
    source: source,
  );
}

/// Both null means the message is not about money.
class SmsReading {
  final SmsCandidate? candidate;
  final LeftOut? leftOut;

  /// The payment app's name; empty for an SMS.
  final String source;

  const SmsReading({this.candidate, this.leftOut, this.source = ''});
}

// Patterns are built once. Those without caseSensitive: false run on a
// lower-cased copy, which is much faster.

// Cheap tests that skip everything that cannot be about money.
final _anyDigit = RegExp('[0-9०-९]');
/// A plain substring check is many times cheaper than a pattern with choices,
/// so most patterns only run when one of their words is there.
bool _any(String s, List<String> words) {
  for (final w in words) {
    if (s.contains(w)) return true;
  }
  return false;
}

/// Whether one of [words] is in [s] without a letter before it, so the "rs" in
/// "hours" is no currency.
bool _starts(String s, List<String> words) {
  for (final w in words) {
    var i = s.indexOf(w);
    while (i >= 0) {
      if (i == 0 || !_isLetter(s.codeUnitAt(i - 1))) return true;
      i = s.indexOf(w, i + 1);
    }
  }
  return false;
}

typedef _Span = ({int start, int end});

bool _isLetter(int c) => c >= 0x61 && c <= 0x7a;

bool _isWordChar(int c) =>
    _isLetter(c) || (c >= 0x30 && c <= 0x39) || c == 0x5f;

/// Where each run of letters starts in one lower-case message, built once so
/// that looking for a word is a lookup instead of a scan.
class _Words {
  final Map<String, List<int>> _at = {};

  _Words(String low) {
    var start = -1;
    for (var i = 0; i <= low.length; i++) {
      if (i < low.length && _isLetter(low.codeUnitAt(i))) {
        if (start < 0) start = i;
      } else if (start >= 0) {
        (_at[low.substring(start, i)] ??= []).add(start);
        start = -1;
      }
    }
  }

  bool any(List<String> words) {
    for (final w in words) {
      if (_at.containsKey(w)) return true;
    }
    return false;
  }

  /// Every place one of [phrases] stands alone in [s]: the message itself, or
  /// a copy with parts blanked out.
  List<_Span> find(String s, List<String> phrases) {
    final found = <_Span>[];
    for (final p in phrases) {
      final space = p.indexOf(' ');
      for (final i in _at[space < 0 ? p : p.substring(0, space)] ?? const []) {
        final end = i + p.length;
        if (!s.startsWith(p, i)) continue;
        if (i > 0 && _isWordChar(s.codeUnitAt(i - 1))) continue;
        if (end < s.length && _isWordChar(s.codeUnitAt(end))) continue;
        found.add((start: i, end: end));
      }
    }
    return found;
  }

  /// [pattern] tried only where one of [words] begins, in message order.
  List<RegExpMatch> matches(RegExp pattern, String s, List<String> words) {
    final at = [for (final w in words) ...?_at[w]]..sort();
    return [
      for (final i in at)
        if (pattern.matchAsPrefix(s, i) case final RegExpMatch m) m
    ];
  }
}

const _foreignCodes = [
  'usd', 'eur', 'aud', 'gbp', 'jpy', 'cny', 'sgd', 'aed', 'qar', 'sar', 'krw', //
  'cad', 'hkd', 'myr', 'thb', r'$',
];
const _currencies = ['rs', 'npr', 'nrs', 'inr', 'रू', 'रु', ..._foreignCodes];
const _accountWords = ['a/c', 'acct', 'account', ..._bareVerbs];
const _bareVerbs = ['debited', 'credited', 'withdrawn', 'deposited'];
/// 1415 is Nepal Telecom: phone balance, not money.
final _telecom = RegExp(
  r'^(?:1415$|(?:ntc?|ncell|smart ?(?:cell|tel)?|namaste(?! ?pay))(?![a-z]))',
);

// Text clean-up.

final _devanagari = RegExp('[०-९]');
final _spaces = RegExp(r'\s+');
final _companySuffix = RegExp(
  r'\b(?:p\.\s?ltd|pvt|ltd|limited)\b\.?',
  caseSensitive: false,
);
final _numberDot = RegExp(r'\bno\.', caseSensitive: false);
final _frm = RegExp(r'\bfrm\b', caseSensitive: false);
final _signature = RegExp(
  r'[\r\n]\s*(?:[A-Z][A-Za-z&]* ){1,4}Bank(?: Ltd\.?| Limited)?\.?\s*$',
);

// "Dr. by NPR 5" and "NPR 5 Cr." are how some banks say debited and credited.
final _drCr = RegExp(
  r'\b([dc])r\b\.?(?= (?:(?:by|with|for) )?(?:npr|nrs|inr|rs)\b)|(?<=\d )([dc])r\b\.?(?! [a-z])',
  caseSensitive: false,
);

String _normalise(String body) {
  var s = body.contains('Bank') ? body.replaceFirst(_signature, '') : body;
  if (_devanagari.hasMatch(s)) {
    s = s.replaceAllMapped(
        _devanagari, (m) => '${m[0]!.codeUnitAt(0) - 0x0966}');
  }
  final low = s.toLowerCase();
  if (_any(low, const ['ltd', 'limited'])) {
    s = s.replaceAll(_companySuffix, ' ');
  }
  if (low.contains('no.')) s = s.replaceAll(_numberDot, 'No');
  if (low.contains('frm')) s = s.replaceAll(_frm, 'from');
  if (low.contains('dr') || low.contains('cr')) {
    s = s.replaceAllMapped(
        _drCr,
        (m) => (m[1] ?? m[2])!.toLowerCase() == 'd' ? 'debited' : 'credited');
  }
  if (_any(s, const ['  ', '\n', '\r', '\t'])) s = s.replaceAll(_spaces, ' ');
  return s.trim();
}

// "If not you..." and "never share your PIN" say nothing about this payment.
final _conditional = RegExp(r'\bif\b[^.!?]*[.!?]?');
final _safetyFooter = RegExp(
  r"(?:please\s+)?\b(?:do not|don't|dont|never)\s+(?:share|disclose|reveal|tell)\b[^.!?]*[.!?]?"
  r'|\b(?:we|bank)\s+(?:will\s+)?never\s+asks?\b[^.!?]*[.!?]?',
);

String _blank(Match m) => ' ' * (m.end - m.start);

// Sentences. A full stop after these is only an abbreviation.
const _abbreviations = {
  'rs', 'no', 'avl', 'av', 'c', 'ac', 'acc', 'amt', 'ref', 'txn', 'npr', 'nrs', //
  'inr', 'dr', 'mr', 'mrs', 'st', 'bal',
};

List<int> _sentenceEnds(String low) {
  final ends = <int>[];
  for (var i = 0; i < low.length; i++) {
    final c = low.codeUnitAt(i);
    if (c == 0x21 || c == 0x3f) {
      ends.add(i);
    } else if (c == 0x2e && (i + 1 == low.length || low[i + 1] == ' ')) {
      var start = i;
      while (start > 0 && _isLetter(low.codeUnitAt(start - 1))) {
        start--;
      }
      if (!_abbreviations.contains(low.substring(start, i))) ends.add(i);
    }
  }
  return ends;
}

int _sentenceOf(int position, List<int> ends) {
  var i = 0;
  while (i < ends.length && ends[i] < position) {
    i++;
  }
  return i;
}

// Messages to leave out.

final _codeWords = RegExp(
  r'\botp\b|one[- ]time (?:password|code|pin)|verification code|security code'
  r'|\bcode(?<!reference code|ref code|merchant code|transaction code)\s*(?:is|:)\s*\d{3,8}\b'
  r'|\bis your (?:\w+ )?(?:code|otp|pin)\b|\byour (?:\w+ )?(?:code|pin) is\b'
  r'|\b(?:use|enter) \d{4,8} to\b',
);
final _codeWord = RegExp(r'\bcode\b');

const _doneWords = [
  'debited', 'credited', 'withdrawn', 'deposited', 'received', 'paid', 'spent', //
  'sent', 'transferred', 'refunded', 'reversed', 'loaded', 'deducted',
  'purchased', 'successful', 'successfully', 'topped up', 'was used for',
  'cleared',
];
final _notYet = RegExp(
  r'(?:will be|to be|can be|would be|shall be|may be|when you|when you have) $',
);

/// A completed-money word in the same sentence as an amount.
bool _isDone(
    _Words words, String low, List<int> ends, List<_Amount> amounts) {
  final withMoney = {for (final a in amounts) _sentenceOf(a.start, ends)};
  return words.find(low, _doneWords).any((m) =>
      !_notYet.hasMatch(
          low.substring(m.start < 20 ? 0 : m.start - 20, m.start)) &&
      withMoney.contains(_sentenceOf(m.start, ends)));
}

const _codeHints = [
  'otp', 'code', 'password', 'pin', 'use', 'enter', //
];
const _failedHints = [
  'failed', 'declined', 'unsuccessful', 'cancelled', 'canceled', 'not', //
  'insufficient', 'rejected', 'could', 'couldn', 'reversed',
];
const _requestHints = [
  'requested', 'request', 'due', 'will', 'pay', 'reminder', 'scheduled', //
  'pending',
];
const _offerHints = [
  'offer', 'offers', 'discount', 'discounts', 'apply', 'up', 'upto', 'next', //
  'win', 'won', 'congratulations', 'claim', 'buy', 'earn', 'enjoy', 'lucky',
  'off', 'get', 'open', 'redeem', 'promocode', 'promo',
];
final _failed = RegExp(
  r"\b(?:failed|declined|unsuccessful|cancell?ed|insufficient|rejected|could not|couldn't"
  r'|not (?:be )?(?:successful|completed|processed)|reversed before completion)\b',
);
final _paidBack = RegExp(
  r'\b(?:has been|have been|is|was) (?:refunded|reversed|credited back)\b(?! before)'
  r'|(?<!will be )\b(?:refunded|credited back) (?:to|in|into) your\b',
);

final _request = RegExp(
  r'\bhas requested\b|\brequested (?:rs|npr|money|payment)\b|\b(?:payment|money) request\b'
  r'|\bis due\b|\bdue (?:date|on)\b'
  r'|\bwill be (?:auto[- ]?)?(?:debited|deducted|charged)\b'
  r'|\b(?:kindly|please) pay\b|\breminder\b|\bscheduled\b|\bis pending\b',
);

final _offer = RegExp(
  r'\boffers?\b|\bdiscount|\bapply now\b|\bup ?to\b|\bon your next\b|\bwin\b|\bwon\b'
  r'|\bcongratulations\b|\bclaim\b|\bbuy\b[^.]{0,30}\bnow\b|\bearn\b|\benjoy\b|\blucky\b'
  r'|\bredeem\b|\bpromo ?code\b'
  r'|\bget\b[^.]{0,20}\d\s?%|\bopen (?:your|an?) account\b|\d\s?% off\b|\bget\b[^.]{0,40}\b(?:cash ?back|off|bonus|free)\b',
);

// Amounts.

const _number = r'(\d+(?:,\d+)*(?:\.\d{1,2})?)';
const _foreign =
    r'(?:usd|eur|aud|gbp|jpy|cny|sgd|aed|qar|sar|krw|cad|hkd|myr|thb)';

const _afterCurrency = '\\.?\\s*[:\\-]?\\s*$_number';
final _prefixed = RegExp('\\b(?:npr|nrs|inr|rs)$_afterCurrency');
final _rupee = RegExp('(?:रू|रु)$_afterCurrency');
final _suffixHint = RegExp(r'\d\s*(?:npr|nrs|rs)\b');
final _suffixed = RegExp(
  '(?<![\\w.,#*/\\-])$_number\\s*(?:npr|nrs|rs)\\b(?!\\.?\\s*\\d)',
);
final _bare = RegExp(
  r'\b(?:(?:debited|credited)\s+(?:by|with|for)|withdrawn|deposited(?:\s+(?:by|with))?)'
  '\\s*:?\\s*$_number(?![\\d/\\-:*])',
);
final _foreignAmount =
    RegExp('(?:\\b$_foreign|\\\$)\\s*\\d|\\d\\s*$_foreign\\b');

const _labelTail = r'\.?[\s:=\-]*(?:(?:is|of|amount|amt|now)\b\.?[\s:=\-]*)*$';
const _chargeWords = r'(?:charges?|chg|fee|commission|tax|tds|vat)';
const _balanceHints = ['bal', 'avail', 'avl', 'remaining', 'limit'];
const _chargeHints = [
  'charge', 'chg', 'fee', 'commission', 'tax', 'tds', 'vat', //
];
final _balanceBefore = RegExp(
    '\\b(?:bal|balance|available|avail|avl|remaining|limit)\\b$_labelTail');
final _chargeBefore = RegExp('\\b$_chargeWords\\b$_labelTail');
final _balanceAfter = RegExp(
  r'^\s*(?:is\s+)?(?:your\s+|the\s+)?(?:available|avl|current|remaining)\s+bal',
);
final _chargeAfter = RegExp(
  r'^\s*(?:as\s+|is\s+)?(?:the\s+)?(?:service\s+|sms\s+|transaction\s+)?'
  '$_chargeWords'
  r'\b(?!\s*[:\-]?\s*(?:of\s+)?(?:npr|nrs|rs|रू|रु|\d))',
);
final _chargeIncluded = RegExp(
  '\\b(?:includ(?:ing|es|ed)|incl|inclusive)\\b[^;]{0,25}\\b$_chargeWords\\b',
);

typedef _Amount = ({double value, int start, int end});

/// Whether [before] ends in a label, trying [pattern] only where one of its
/// words starts rather than at every place.
bool _labelled(String before, List<String> hints, RegExp pattern) {
  for (final w in hints) {
    final i = before.lastIndexOf(w);
    if (i >= 0 && pattern.matchAsPrefix(before, i) != null) return true;
  }
  return false;
}

({List<_Amount> main, List<_Amount> charges}) _amounts(
    _Words words, String low) {
  final main = <_Amount>[];
  final charges = <_Amount>[];
  final used = <int>{};
  for (final matches in [
    words.matches(_prefixed, low, const ['rs', 'npr', 'nrs', 'inr']),
    if (low.contains('रू') || low.contains('रु')) _rupee.allMatches(low),
    if (words.any(const ['rs', 'npr', 'nrs']) && _suffixHint.hasMatch(low))
      _suffixed.allMatches(low),
    words.matches(_bare, low, _bareVerbs),
  ]) {
    for (final m in matches) {
      final raw = m.group(1)!;
      // Where the digits start: the same number may match two patterns.
      if (!used.add(m.start + m[0]!.lastIndexOf(raw))) continue;
      final value = double.tryParse(raw.replaceAll(',', ''));
      if (value == null || value <= 0) continue;
      // Labels sit right beside their amount; no need to search further.
      final before = low.substring(m.start < 40 ? 0 : m.start - 40, m.start);
      final after = low.substring(
          m.end, m.end + 40 > low.length ? low.length : m.end + 40);
      if (_labelled(before, _balanceHints, _balanceBefore) ||
          (after.contains('bal') &&
              _balanceAfter.matchAsPrefix(after) != null)) {
        continue;
      }
      final a = (value: value, start: m.start, end: m.end);
      if (_labelled(before, _chargeHints, _chargeBefore) ||
          (_any(after, _chargeHints) &&
              _chargeAfter.matchAsPrefix(after) != null)) {
        charges.add(a);
      } else {
        main.add(a);
      }
    }
  }
  return (main: main, charges: charges);
}

const _moneyVerbs = [
  'debited', 'credited', 'withdrawn', 'withdrawal', 'paid', 'spent', 'sent', //
  'transferred', 'purchase', 'purchased', 'payment', 'received', 'deposited',
  'refund', 'refunded', 'reversed', 'reversal', 'loaded', 'load', 'cashback',
  'cash back', 'charged', 'deducted', 'debit', 'credit', 'deposit',
  'topped up', 'recharged', 'used', 'cleared',
];

/// An account, card or cheque: the message is about the owner's own money.
final _accountMention = RegExp(
  r'\ba/c\b|\bacct?\b|\baccount\b|\bcard\b|\bcheque\b|[#*x]{2,}\d{2,}|\d[x*#]{2,}\d',
);

int _distance(_Amount a, List<_Span> verbs) {
  var best = 1 << 30;
  for (final v in verbs) {
    final gap = v.end <= a.start ? a.start - v.end : v.start - a.end;
    if (gap < best) best = gap;
  }
  return best;
}

// Direction.

final _cardWords = RegExp(r'\b(?:credit|debit)(?= (?:card|limit)\b)');
final _outPhrase = RegExp(
    r'\breceived your payment\b|\byour payment\b[^.]{0,60}\breceived\b');
final _inPhrase = RegExp(
  r"\b(?:you have received|you've received|received a payment|sent you"
  r'|(?:paid|sent|transferred) to (?:you\b|your (?:a/c|account)\b))',
);
// Only the wallet itself means "in" when it says these.
final _intoWallet = RegExp(
  r'\b(?:sent|transferred) to your (?:wallet|e-?sewa|khalti|ime ?pay)\b'
  r'|\bwallet (?:has been |was |is )?(?:topped up|loaded)\b',
);
final _creditedToYour = RegExp(r'\bcredited to your\b');
final _creditedTo = RegExp(r'\bcredited to\b');
final _yoursDebited =
    RegExp(r'\byour\b(?:(?!credited)[^.;]){0,40}?\bdebited\b');
final _yoursCredited =
    RegExp(r'\byour\b(?:(?!debited)[^.;]){0,40}?\bcredited\b');
const _undecided = ['transfer', 'transaction', 'txn', 'load'];

// "Fund transfer of NPR 5.00 to ..." is money out.
final _transferTo = RegExp(
    r'\b(?:transfer|trf)\b(?=(?:[^.]|\.\d){0,40}?\bto\b(?! your))');

/// Stronger words first: "payment reversal" is money in.
List<({List<String> out, List<String> into})> _tiers(bool wallet) => [
      (
        out: [
          'debited', 'withdrawn', 'paid', 'spent', 'sent', 'deducted', //
          'transferred to', 'topped up', 'recharged', 'used for',
          'cleared from', if (!wallet) 'loaded',
        ],
        into: [
          'credited', 'received', 'deposited', 'refunded', 'reversed', //
          'transferred from', 'cleared to', 'cleared into',
          if (wallet) 'loaded',
        ],
      ),
      (
        out: ['debit', 'withdrawal', 'withdraw', 'charged', 'purchase', 'purchased'],
        into: ['refund', 'reversal', 'cashback', 'cash back', 'credit', 'deposit'],
      ),
      (out: ['payment'], into: []),
    ];
final _bankTiers = _tiers(false);
final _walletTiers = _tiers(true);

final _billReceived = RegExp(
    r'\b(?:card|loan)\b[^.]{0,30}\bpayment\b[^.]{0,60}\breceived\b');

/// True = money in, false = out, null = no sign of either.
({bool? isIncome, bool clear})? _direction(
    _Words words, String text, _Amount amount, bool wallet) {
  const unsure = (isIncome: null, clear: false);
  bool has(List<String> phrases) => words.find(text, phrases).isNotEmpty;
  if (words.any(const ['your']) &&
      words.any(const ['received']) &&
      _outPhrase.hasMatch(text)) {
    return (isIncome: false, clear: true);
  }
  if (has(const ['transferred from your'])) {
    return (isIncome: false, clear: true);
  }
  // Paying off a card or loan: not income, and the bank may tell it twice.
  if (words.any(const ['card', 'loan']) &&
      words.any(const ['received']) &&
      _billReceived.hasMatch(text)) {
    return (isIncome: false, clear: false);
  }
  if (words.any(const ['received', 'sent', 'paid', 'transferred', 'wallet']) &&
      !has(const ['debited', 'from your']) &&
      (_inPhrase.hasMatch(text) || (wallet && _intoWallet.hasMatch(text)))) {
    return (isIncome: true, clear: true);
  }

  if (has(const ['debited']) && has(const ['credited'])) {
    if (_creditedToYour.hasMatch(text)) return (isIncome: true, clear: true);
    if (_creditedTo.hasMatch(text)) return (isIncome: false, clear: true);
    final mineOut = _yoursDebited.hasMatch(text);
    final mineIn = _yoursCredited.hasMatch(text);
    if (mineOut != mineIn) return (isIncome: mineIn, clear: true);
    return unsure;
  }

  for (final tier in wallet ? _walletTiers : _bankTiers) {
    final out = words.find(text, tier.out);
    final into = words.find(text, tier.into);
    if (tier.out.first == 'payment' &&
        words.any(const ['trf', 'transfer'])) {
      final m = _transferTo.firstMatch(text);
      if (m != null) out.add((start: m.start, end: m.end));
    }
    if (out.isEmpty && into.isEmpty) continue;
    if (out.isEmpty) return (isIncome: true, clear: true);
    if (into.isEmpty) return (isIncome: false, clear: true);
    return (
      isIncome: _distance(amount, into) < _distance(amount, out),
      clear: false,
    );
  }
  return has(_undecided) ? unsure : null;
}

// Remarks, reference, other side, kind.

final _remarksStart = RegExp(
  r'\b(?:remarks?|rmks?|particulars|desc(?:ription)?)\b\s*[:\-]?\s*|\bfor\s*:\s*',
);
final _remarksEnd = RegExp(
  r'\.(?=\s|$)|[,;]?\s*\b(?=av(?:l|ail(?:able)?)?\.?\s*bal|balance\b|bal\s*[:.]|new bal'
  r'|ref(?:erence)?\s*(?:no|code|id)?\s*[:#]|txn\s*id\b|transaction id\b|utr\b|charge\s*(?::|npr|rs)'
  r'|never\b|do not\b|please\b|thank|if\b)',
);

const _remarkWords = [
  'remarks', 'remark', 'rmks', 'rmk', 'particulars', 'desc', 'description', //
  'for',
];

({String text, int start, int end}) _remarks(
    _Words words, String text, String low) {
  final m = words.matches(_remarksStart, low, _remarkWords).firstOrNull;
  if (m == null) return (text: '', start: 0, end: 0);
  final stop = _remarksEnd.firstMatch(low.substring(m.end));
  final end = stop == null ? low.length : m.end + stop.start;
  return (text: text.substring(m.end, end).trim(), start: m.start, end: end);
}

final _date = RegExp(r'^\d{1,4}[\-/]\d{1,2}[\-/]\d{1,4}$');
final _phone = RegExp(r'^(?:977-?)?9[678]\d{8}$');
final _labelledReference = RegExp(
  r'\b(?:ref(?:erence)?(?:\s*(?:no|number|code|id))?|txn(?:\s*(?:id|no|code))?'
  r'|transaction\s*(?:id|code|no)|trace(?:\s*(?:no|id))?|utr(?:\s*no)?)\b'
  r'\s*[.:#\-]*\s*(?:is\s+)?([a-z0-9][a-z0-9/\-]*)',
);
final _hasDigit = RegExp(r'\d');
final _trailingJoins = RegExp(r'[\-/]+$');
final _remarkParts = RegExp(r'[,;:/]');
final _referenceShape = RegExp(r'^[A-Za-z0-9\-]{6,}$');
final _longMask = RegExp(r'x{3,}', caseSensitive: false);

bool _isReference(String t) =>
    _hasDigit.hasMatch(t) && !_date.hasMatch(t) && !_phone.hasMatch(t);

const _referenceWords = [
  'ref', 'reference', 'refno', 'txn', 'txnid', 'txnno', 'transaction', //
  'trace', 'utr',
];

String _reference(_Words words, String text, String low, String remarks) {
  for (final m in words.matches(_labelledReference, low, _referenceWords)) {
    // The group ends the match, so its place in the original is known.
    final t = text
        .substring(m.end - m.group(1)!.length, m.end)
        .replaceAll(_trailingJoins, '');
    if (t.length >= 3 && _isReference(t)) return t;
  }
  final parts = remarks.split(_remarkParts);
  if (parts.length < 2) return '';
  final last = parts.last.trim();
  final before = parts[parts.length - 2].trim().toLowerCase();
  final shaped = _referenceShape.hasMatch(last) &&
      !_longMask.hasMatch(last) &&
      !before.endsWith('a/c') &&
      !before.endsWith(' a');
  return shaped && _isReference(last) ? last : '';
}

const _numberToken = r'((?=[x*#]*\d)[0-9x*#]{4,})(?![0-9a-z])';
const _beforeNumber =
    r'\s+(?:(?:your|a/c|ac|account|acct|mobile|wallet|number|no|id|esewa|khalti|ime ?pay)\b\.?\s*:?\s*)*';
final _toNumber = RegExp('\\bto$_beforeNumber$_numberToken');
final _fromNumber = RegExp('\\bfrom$_beforeNumber$_numberToken');
final _loadNumber = RegExp('\\bload(?:ed)?\\s*[/\\-:]\\s*$_numberToken');
final _remarkNumber =
    RegExp(r'\b9[678][\dx*#]{8}(?![0-9a-z])|[x*#]{2,}\d{3,}');
final _masks = RegExp(r'[x#]');
final _usableEnd = RegExp(r'\d{3}$');

/// Empty unless enough end digits show to tell one number from another.
String _otherNumber(
    _Words words, String low, String remarks, bool isIncome) {
  final m = words
          .matches(isIncome ? _fromNumber : _toNumber, low,
              [isIncome ? 'from' : 'to'])
          .firstOrNull ??
      words.matches(_loadNumber, low, const ['load', 'loaded']).firstOrNull;
  final raw = (m?.group(1) ??
          _remarkNumber.firstMatch(remarks.toLowerCase())?[0] ??
          '')
      .replaceAll(_masks, '*');
  return _usableEnd.hasMatch(raw) ? raw : '';
}

final _wallets = {
  'eSewa': RegExp(r'\be-?sewa|\besew\b'),
  'Khalti': RegExp(r'\bkhalti'),
  'IME Pay': RegExp(r'\bime ?pay'),
};

String _otherName(_Words words, String low, String sender) {
  if (!words.any(const ['esewa', 'esew', 'sewa', 'khalti', 'ime', 'imepay'])) {
    return '';
  }
  for (final w in _wallets.entries) {
    if (!w.value.hasMatch(sender) && w.value.hasMatch(low)) return w.key;
  }
  return '';
}

/// A person's mobile number or a bare short code: not a named bank, so unsure.
final _numberSender = RegExp(r'^(?:(?:\+?977-?)?9[678]\d{8}|\d{3,6})$');

final _walletSender = RegExp(r'esewa|khalti|ime ?pay');

final _refund = RegExp(r'\b(?:refund(?:ed)?|reversal|reversed)\b');
final _cash = RegExp(
  r'\bcwdr\b|\bcash\s+(?:withdraw(?:al|n)?|wdl)\b|\bat (?:\w+ )?atm\b'
  r'|\batm\b[^.;]{0,20}?\b(?:withdraw(?:al|n)?|wdl|cash)\b'
  r'|\b(?:withdrawn|withdrawal|wdl|cash)\b[^.;]{0,30}?\b(?:from|at|via|through)\s+(?:\w+\s+)?atm\b',
);
final _load = RegExp(
  r'\b(?:e-?sewa|esew|khalti|ime ?pay|wallet)\s*[\-/_]?\s*(?:load(?:ed)?|top ?up)\b'
  r'|\bload(?:ed)?\s+(?:to|in|into)\s+(?:your\s+)?(?:e-?sewa|khalti|ime ?pay|wallet)\b'
  r'|\bloaded\b.*\bwallet\b|\bwallet (?:has been |was |is )?(?:topped up|loaded)\b'
  r'|\b(?:transferred|sent)\s+to\s+(?:your\s+)?(?:e-?sewa|khalti|ime ?pay)\b',
);
final _walletToBank = RegExp(
  r'\b(?:withdraw\w*|transferred|sent)\b[^.;]{0,30}?\bto\s+(?:your\s+)?(?:\w+\s+)?bank\b',
);
final _imePay = RegExp(r'\bime ?pay\b');

/// Airtime: the number in it is a phone, not an account.
final _phoneTopUp = RegExp(r'\b(?:top ?up|topped up|recharged?)\b');
bool _isTopUp(_Words words, String low) =>
    words.any(const ['top', 'topup', 'topped', 'recharge', 'recharged']) &&
    _phoneTopUp.hasMatch(low);
final _merchantPay = RegExp(r'\b[fnp]?qr\b|fonepay|nepalpay|\bmerchant\b');
final _transfer = RegExp(
  r'\bfund ?(?:transfer|trf)|\btrf\b|\bibft\b|connect ?ips|\bc-?ips\b'
  r'|\btransferred (?:to|from)\b|\bsent (?:to|you)\b|\bhas sent\b',
);

MoneyKind _kind(
    _Words words, String low, bool wallet, bool isIncome, String other) {
  bool says(List<String> hints, RegExp re) =>
      words.any(hints) && re.hasMatch(low);
  if (says(const ['refund', 'refunded', 'reversal', 'reversed'], _refund)) {
    return MoneyKind.refund;
  }
  if (!isIncome && says(const ['atm', 'cash', 'cwdr'], _cash)) {
    return MoneyKind.cash;
  }
  if (says(const ['load', 'loaded', 'top', 'topup', 'wallet', 'sent', 'transferred', 'esew'], _load) ||
      (wallet
          ? says(const ['bank'], _walletToBank)
          : says(const ['ime', 'imepay'], _imePay))) {
    return MoneyKind.load;
  }
  if (says(const ['qr', 'fpqr', 'nqr', 'pqr', 'fonepay', 'nepalpay', 'merchant'],
          _merchantPay) ||
      _isTopUp(words, low)) {
    return MoneyKind.payment;
  }
  if (other.isNotEmpty ||
      says(const [
        'trf', 'fund', 'fundtransfer', 'fundtrf', 'ibft', 'cips', 'connectips', //
        'connect', 'ips', 'sent', 'transferred',
      ], _transfer)) {
    return MoneyKind.transfer;
  }
  return MoneyKind.payment;
}

// Merchant and note.

final _nameLead = RegExp(r'\b(at|to|from)\b\s+');
// QR and connectIPS remarks name the other side between separators.
final _taggedName = RegExp(
    r'\b(?:f?n?p?qr(?: ?payment)?|c-?ips|ibft)\s*[:/,\-]\s*([^:/,;|.]+)');
final _nameEnd = RegExp(r'[,;:/()!?|]|\.(?=\s|$)');
// "and" stays inside a name unless a new clause follows it.
final _nameStop = RegExp(
  r'(?:^|\s)(?:(?:on|dated|date|ref|reference|txn|transaction|trace|for|avl|av|bal|balance'
  r'|remarks?|rmk|via|through|using|is|has|have|was|successful|successfully|completed'
  r'|with|at|from|to|by|of|towards|thank|please|a/c|ac(?= ?[#*x\d]))(?=[\s,;:.#*(]|$)'
  r'|and(?=\s+(?:your|you|the|get|earn|win|credited|debited|avl|balance|charge|ref)\b))',
);
const _notNames = {
  'a', 'an', 'the', 'your', 'you', 'our', 'my', 'this', 'any', 'be', 'ac', //
  'account', 'acct', 'wallet', 'bank', 'atm', 'mobile', 'cips', 'ibft', 'npr',
  'rs', 'know', 'view', 'check', 'block', 'report', 'avoid', 'get',
};
final _numberOrMask = RegExp(r'\d{3,}|[*#]|x{3,}', caseSensitive: false);
final _alphanumeric = RegExp('[A-Za-z0-9]');
final _notLetters = RegExp('[^a-z]');
final _notAName = RegExp(
  r'^(?:www\.|https?\b)|\byour\b|\b(?:account|wallet)$'
  // "Reply STOP to stop all texts", "from registered mobile".
  r'|^(?:stop(?! ?&| n )|dispute|use|opt|unsubscribe|registered|top[- ]?up|merchant site)\b',
);

String _letters(String s) => s.toLowerCase().replaceAll(_notLetters, '');

final _joinedRemark = RegExp(r'\s+-\s|(?<=[A-Z]{2})-(?=[a-z\u0900-\u097F])');

/// The name [raw] starts with, or nothing when it is not one.
String cleanName(String raw, String sender) {
  var s = raw.split(_joinedRemark).first;
  final stop = _nameStop.firstMatch(s.toLowerCase());
  if (stop != null) s = s.substring(0, stop.start);
  final words = s
      .split(_nameEnd)
      .first
      .trim()
      .split(' ')
      .takeWhile((w) => !_numberOrMask.hasMatch(w))
      .toList();
  while (words.isNotEmpty && !words.last.contains(_alphanumeric)) {
    words.removeLast();
  }
  final name = words.join(' ');
  final letters = _letters(name);
  if (name.length < 2 || letters.isEmpty) return '';
  final lower = name.toLowerCase();
  if (_notNames.contains(lower.split(' ').first)) return '';
  if (_notAName.hasMatch(lower)) return '';
  final from = _letters(sender);
  if (from.length >= 3 &&
      (letters.contains(from) ||
          (letters.length >= 3 && from.contains(letters)))) {
    return '';
  }
  if (name != name.toUpperCase()) return name;
  // A lone short word is likely initials: KFC, NEA.
  if (words.length == 1 && name.length <= 3) return name;
  return words
      .map((w) => w == 'AND' || w.isEmpty
          ? w.toLowerCase()
          : '${w[0]}${w.substring(1).toLowerCase()}')
      .join(' ');
}

String _merchant(
    _Words words, String text, String low, String sender, bool isIncome) {
  final tagged = words.matches(_taggedName, low,
      const ['qr', 'fpqr', 'nqr', 'cips', 'ibft']).firstOrNull;
  if (tagged != null) {
    final name = cleanName(
        text.substring(tagged.end - tagged.group(1)!.length, tagged.end),
        sender);
    if (name.isNotEmpty) return name;
  }
  final leads = words.matches(_nameLead, low, const ['at', 'to', 'from']);
  for (final lead in isIncome ? const ['from', 'at'] : const ['at', 'to', 'from']) {
    for (final m in leads) {
      if (m.group(1) != lead) continue;
      final name = cleanName(text.substring(m.end), sender);
      if (name.isNotEmpty) return name;
    }
  }
  return '';
}

/// "NAME-remark" or " - remark" closing a message.
final _closingRemark = RegExp(r'^(?:\s+-\s+|-(?=[a-z\u0900-\u097F]))([^.\-]{1,60})\.?$');
final _closingNoise = RegExp(
  r'\b(?:thank|call|info|bal|balance|rs|npr|ref|txn)\b',
  caseSensitive: false,
);

String _trailingRemark(String text, String merchant) {
  if (merchant.isEmpty) return '';
  final at = text.toLowerCase().lastIndexOf(merchant.toLowerCase());
  if (at < 0) return '';
  final rest = text.substring(at + merchant.length).trimRight();
  final found = _closingRemark.firstMatch(rest)?[1]?.trim() ?? '';
  return _closingNoise.hasMatch(found) ? '' : found;
}

final _longNumber =
    RegExp(r'(?<![A-Za-z0-9])[0-9Xx*#]*\d[0-9Xx*#]{3,}(?![A-Za-z0-9])');
final _maskedNumber = RegExp(r'(?<![A-Za-z0-9])[Xx*#]{2,}\d+');
final _repeatedJoins = RegExp(r'([,;:/|\-])(?:\s*[,;:/|\-])+');
final _looseEnd = RegExp(
  r'(?:[\s,;:/|.\-]+|\b(?:to|from|a/c|ac)\b)$',
  caseSensitive: false,
);

String _note(String remarks, String reference, String merchant) {
  var s = remarks;
  if (reference.isNotEmpty) s = s.replaceAll(reference, '');
  if (merchant.isNotEmpty) {
    final at = s.toLowerCase().indexOf(merchant.toLowerCase());
    if (at >= 0) s = s.replaceRange(at, at + merchant.length, '');
  }
  s = s
      .replaceAll(_longNumber, '')
      .replaceAll(_maskedNumber, '')
      .replaceAllMapped(_repeatedJoins, (m) => m[1]!)
      .replaceAll(_spaces, ' ');
  while (_looseEnd.hasMatch(s)) {
    s = s.replaceFirst(_looseEnd, '');
  }
  s = s.trim();
  return s.length > 80 ? s.substring(0, 80).trim() : s;
}

String _modeFor(String sender) {
  final s = sender.toLowerCase();
  if (s.contains('esewa') ||
      s.contains('khalti') ||
      s.contains('fonepay') ||
      s.contains('imepay')) {
    return 'ewallet';
  }
  return 'bank';
}

/// Senders that are a bank or a wallet; only their offers are worth listing.
final _moneySender = RegExp(
  r'bank|alert|esewa|khalti|ime ?pay|fonepay|^(?:nabil|gbime|laxmi|nic|ebl'
  r'|sbl|nmb|nbl|mbl|rbb|adbl|sanima|prabhu|kumari|ctzn|citizen|himal|everest'
  r'|nimb|hbl|scb|sbi|pcbl|czbl|kamana|garima|muktinath|jyoti|shine|mega)',
);

/// Reads one message. When [allowedSenders] is non-empty, anything else is
/// junk; telecom companies count only when listed there.
SmsReading readSms({
  required String id,
  required String sender,
  required String body,
  required int dateMs,
  List<String> allowedSenders = const [],
}) {
  const nothing = SmsReading();
  final from = sender.toLowerCase();
  if (allowedSenders.isNotEmpty) {
    final ok = allowedSenders.any((a) {
      final t = a.trim().toLowerCase();
      return t.length >= 2 && (from.contains(t) || t.contains(from));
    });
    if (!ok) return nothing;
  } else if (_telecom.hasMatch(from)) {
    return nothing;
  }
  if (!_anyDigit.hasMatch(body)) return nothing;
  final raw = body.toLowerCase();
  if (!_starts(raw, _currencies) && !_any(raw, _accountWords)) return nothing;
  final known = readBankSms(
    id: id,
    sender: sender,
    body: body,
    dateMs: dateMs,
  );
  if (known != null) return SmsReading(candidate: known);

  // [text] keeps the original case; [low] is what gets matched. Both stay the
  // same length, so a place found in one is the place in the other.
  var text = _normalise(body);
  var low = text.toLowerCase();
  if (low.length != text.length) text = low;
  final full = low;
  for (final re in [
    if (low.contains('if ')) _conditional,
    if (_any(low, const ['never', 'do not', "don't", 'dont'])) _safetyFooter,
  ]) {
    for (final m in re.allMatches(low).toList()) {
      low = low.replaceRange(m.start, m.end, _blank(m));
      text = text.replaceRange(m.start, m.end, _blank(m));
    }
  }

  final words = _Words(low);
  // "credit card" is not a credit. "limit" stays behind to label its amount.
  var verbText = words.any(const ['card', 'limit'])
      ? low.replaceAllMapped(_cardWords, (m) => 'x' * m[0]!.length)
      : low;
  final found = _amounts(words, low);
  final foreign = (words.any(_foreignCodes) || low.contains(r'$')) &&
      _foreignAmount.hasMatch(low);
  if (found.main.isEmpty && found.charges.isEmpty && !foreign) return nothing;

  final ends = _sentenceEnds(low);
  final done = _isDone(words, low, ends, [...found.main, ...found.charges]);
  SmsReading out(LeftOut why) => SmsReading(leftOut: why);
  // An OTP message may name the code only beside the footer.
  // An OTP message may name the code only beside the footer, which is why the
  // whole message is looked at when nothing says money has moved.
  final blanked = !identical(full, low);
  if ((words.any(_codeHints) && _codeWords.hasMatch(low)) ||
      (!done &&
          blanked &&
          (_codeWords.hasMatch(full) ||
              (_safetyFooter.hasMatch(full) && _codeWord.hasMatch(full))))) {
    return out(LeftOut.code);
  }
  if (words.any(_failedHints) &&
      _failed.hasMatch(low) &&
      !_paidBack.hasMatch(low)) {
    return out(LeftOut.failed);
  }
  if (!done && words.any(_requestHints) && _request.hasMatch(low)) {
    return out(LeftOut.request);
  }
  if (!done && words.any(_offerHints) && _offer.hasMatch(low)) {
    return allowedSenders.isNotEmpty || _moneySender.hasMatch(from)
        ? out(LeftOut.offer)
        : nothing;
  }

  // Only asked when nothing else settles it.
  late final mentionsAccount = _accountMention.hasMatch(low);
  // A charge with nothing else is the payment itself.
  final amounts = found.main.isNotEmpty ? found.main : found.charges;
  if (amounts.isEmpty) {
    return mentionsAccount || words.find(low, _moneyVerbs).isNotEmpty
        ? out(LeftOut.otherCurrency)
        : nothing;
  }

  // "Tax NPR 2 deducted." must not argue with the sentence about the money.
  if (found.main.isNotEmpty) {
    final mainAt = {for (final a in found.main) _sentenceOf(a.start, ends)};
    for (final c in found.charges) {
      final i = _sentenceOf(c.start, ends);
      if (mainAt.contains(i)) continue;
      final start = i == 0 ? 0 : ends[i - 1] + 1;
      final end = i < ends.length ? ends[i] : verbText.length;
      verbText = verbText.replaceRange(start, end, ' ' * (end - start));
    }
  }

  final verbs = words.find(verbText, _moneyVerbs);
  final ranked = [...amounts]..sort((a, b) {
    final d = _distance(a, verbs).compareTo(_distance(b, verbs));
    return d != 0 ? d : a.start.compareTo(b.start);
  });
  final amount = ranked.first;
  final nearest = _distance(amount, verbs);
  final twoEqual = ranked.any((a) =>
      a.value != amount.value && _distance(a, verbs) - nearest <= 1);

  // Remarks can hold words like "received"; read direction without them first.
  final remarks = _remarks(words, text, low);
  // Blanked, not cut: every word is looked up at its place in the message.
  final withoutRemarks = verbText.replaceRange(
    remarks.start,
    remarks.end,
    ' ' * (remarks.end - remarks.start),
  );
  final wallet = _walletSender.hasMatch(from);
  // A bank's money message is never dropped for using words not known here.
  final direction = _direction(words, withoutRemarks, amount, wallet) ??
      _direction(words, verbText, amount, wallet) ??
      (mentionsAccount ? (isIncome: null, clear: false) : null);
  if (direction == null) return nothing;
  final isIncome = direction.isIncome ?? false;

  var charge = 0.0;
  if (found.main.isNotEmpty && !_chargeIncluded.hasMatch(low)) {
    for (final c in found.charges) {
      if (c.value < amount.value) charge += c.value;
    }
  }
  final reference = _reference(words, text, low, remarks.text);
  var other = _otherNumber(words, low, remarks.text, isIncome);
  final kind = _kind(words, low, wallet, isIncome, other);
  if (kind != MoneyKind.load && _isTopUp(words, low)) other = '';
  final merchant =
      kind == MoneyKind.cash
      ? ''
      : _merchant(words, text, low, sender, isIncome);
  var note = _note(remarks.text, reference, merchant);
  if (note.isEmpty) note = _trailingRemark(text, merchant);
  // A known bank's narration that fits no entry is still worth showing whole.
  if (note.isEmpty && merchant.isEmpty) note = bankNarration(sender, body);

  return SmsReading(
    candidate: SmsCandidate(
      id: id,
      sender: sender,
      body: body,
      date: DateTime.fromMillisecondsSinceEpoch(dateMs),
      amount: amount.value,
      isIncome: isIncome,
      merchant: merchant,
      mode: _modeFor(sender),
      note: note,
      reference: reference,
      charge: charge,
      kind: kind,
      other: other,
      otherName: _otherName(words, low, from),
      clear: direction.clear &&
          !twoEqual &&
          (allowedSenders.isNotEmpty ||
              !_numberSender.hasMatch(sender.replaceAll(' ', ''))),
    ),
  );
}

/// Returns null when the SMS is not a recognizable transaction.
SmsCandidate? parseSms({
  required String id,
  required String sender,
  required String body,
  required int dateMs,
  List<String> allowedSenders = const [],
}) =>
    readSms(
      id: id,
      sender: sender,
      body: body,
      dateMs: dateMs,
      allowedSenders: allowedSenders,
    ).candidate;


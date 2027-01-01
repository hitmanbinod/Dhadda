import 'sms_parse.dart';

/// Reads a payment app's notification. Home amounts are rewritten the way
/// banks write them and the SMS reader does the rest, so both keep one set of
/// rules. A direction or an amount is never guessed. Pure Dart.

/// A notification as the phone kept it.
class AppNotice {
  final String id;
  final String package;
  final String label;
  final String title;
  final String text;
  final int dateMs;

  const AppNotice({
    required this.id,
    required this.package,
    required this.label,
    required this.title,
    required this.text,
    required this.dateMs,
  });

  factory AppNotice.fromMap(Map<Object?, Object?> map) {
    String text(String key) => map[key] is String ? map[key] as String : '';
    return AppNotice(
      id: text('id'),
      package: text('package'),
      label: text('label'),
      title: text('title'),
      text: text('text'),
      dateMs: map['dateMs'] is num ? (map['dateMs'] as num).toInt() : 0,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AppNotice &&
      other.id == id &&
      other.package == package &&
      other.label == label &&
      other.title == title &&
      other.text == text &&
      other.dateMs == dateMs;

  @override
  int get hashCode => Object.hash(id, package, label, title, text, dateMs);
}

const _googleWallet = 'com.google.android.apps.walletnfcrel';
const _samsungWallet = 'com.samsung.android.spay';
const _esewa = 'com.f1soft.esewa';

/// Matched against the package and the app's name.
final _eWallet = RegExp(
  r'e-?sewa|khalti|ime ?pay|prabhu ?pay|paypal|venmo|cash ?app|squareup\.cash'
  r'|revolut|phonepe|paytm|google ?pay|\bgpay\b|nbu\.paisa|easypaisa|jazzcash'
  r'|bkash|nagad|m-?pesa|alipay',
);

// Money.

const _homeMarks = <String, List<String>>{
  'NPR': ['npr', 'nrs', 'rs', 'रू', 'रु'],
  'INR': ['inr', 'rs', 'रू', 'रु', '₹'],
  'USD': ['usd', r'us$', r'$'],
  'EUR': ['eur', '€'],
  'GBP': ['gbp', '£'],
  'AUD': ['aud', r'au$', r'a$', r'$'],
  'CAD': ['cad', r'ca$', r'c$', r'$'],
  'AED': ['aed', 'dhs', 'د.إ'],
  'JPY': ['jpy', r'jp¥', '¥', '￥', '円'],
  'CNY': ['cny', 'rmb', r'cn¥', '¥', '￥', '元'],
};

/// Every way of writing money that is recognised, longest first.
const _marks = [
  r'us$', r'au$', r'ca$', r'hk$', r'nz$', r'mx$', r'a$', r'c$', r's$', r'r$', //
  r'jp¥', r'cn¥', 'د.إ',
  'npr', 'nrs', 'inr', 'usd', 'eur', 'gbp', 'aud', 'cad', 'aed', 'jpy', 'cny',
  'rmb', 'pkr', 'bdt', 'lkr', 'idr', 'php', 'kes', 'ngn', 'vnd', 'thb', 'krw',
  'brl', 'chf', 'sek', 'nok', 'dkk', 'pln', 'zar', 'sar', 'qar', 'sgd', 'myr',
  'hkd', 'nzd', 'kwd', 'omr', 'bhd', 'egp', 'rub', 'mxn', 'ghs', 'ugx', 'tzs',
  'try', 'dhs', 'ksh', 'rs', 'rp', 'rm', 'tk', 'zł', 'kr', 'रू', 'रु', '₹', //
  r'$', '£', '€', '¥', '￥', '₩', '₱', '৳', '₦', '₫', '฿', '元', '円',
];

/// Grouped in threes by one of , . or a space, in twos as in 1,25,000, or not
/// at all, with up to two decimals. Never on into the date that follows.
const _number =
    r'(?:\d{1,3}(?:,\d{2})+,\d{3}(?!\d)'
    '|\\d{1,3}(?<sep>[,.\u00a0\u202f ])\\d{3}(?!\\d)(?:\\k<sep>\\d{3}(?!\\d))*'
    r'|\d+)(?:[.,]\d{1,2}(?!\d))?|[.]\d{1,2}(?!\d)';
const _gap = '[ \u00a0\u202f]*';

final _markPattern = _marks.map(RegExp.escape).join('|');
final _before = RegExp(
  '(?<![\\p{L}])($_markPattern)(?:(?<=[\\p{L}\\p{M}])\\.)?$_gap[:\\-]?$_gap($_number)(?![\\d])',
  caseSensitive: false,
  unicode: true,
);
final _after = RegExp(
  '(?<![\\d.,/*#]|\\d:|[\\p{L}\\d]-)($_number)$_gap($_markPattern)(?![\\p{L}])'
  '(?!\\.?$_gap[:\\-]?$_gap\\d)',
  caseSensitive: false,
  unicode: true,
);
final _scale = RegExp(
  r'^\s?(?:k|m|mn|lakhs?|lac|crore|million|billion|thousand|लाख|करोड|हजार)'
  r'(?![\p{L}])',
  caseSensitive: false,
  unicode: true,
);
final _separator = RegExp('[,.\u00a0\u202f ]');

/// The last separator before one or two digits is the decimal point; any
/// other groups thousands.
double? _value(String raw, String currency) {
  // In rupees a point never groups: "Rs. 7.000" is seven.
  if ((currency == 'NPR' || currency == 'INR') &&
      _threeDecimals.hasMatch(raw)) {
    return double.tryParse(raw);
  }
  final last = raw.lastIndexOf(_separator);
  final decimals = last >= 0 && raw.length - last - 1 <= 2;
  // "0.500" is not five hundred.
  if (!decimals && raw.startsWith(RegExp(r'0[,. ]'))) return null;
  final whole = (decimals ? raw.substring(0, last) : raw).replaceAll(
    _separator,
    '',
  );
  return double.tryParse(
    decimals ? '$whole.${raw.substring(last + 1)}' : whole,
  );
}

final _threeDecimals = RegExp(r'^\d+\.\d{3}$');

typedef _Money = ({int start, int end, double value, bool home});

List<_Money> _money(String text, String currency) {
  final home = _homeMarks[currency] ?? [currency.toLowerCase()];
  final found = <_Money>[];
  void add(RegExpMatch m, String mark, String raw) {
    // "try 5" is a word; only the code in capitals is money.
    if (mark.toLowerCase() == 'try' && mark != 'TRY') return;
    if (found.any((x) => m.start < x.end && x.start < m.end)) return;
    if (_scale.hasMatch(text.substring(m.end))) return;
    final value = _value(raw, currency);
    if (value == null || value <= 0) return;
    found.add((
      start: m.start,
      end: m.end,
      value: value,
      home: home.contains(mark.toLowerCase()),
    ));
  }

  for (final m in _before.allMatches(text)) {
    add(m, m[1]!, m[2]!);
  }
  for (final m in _after.allMatches(text)) {
    add(m, m[3]!, m[1]!);
  }
  return found..sort((a, b) => a.start.compareTo(b.start));
}

final _balanceLead = RegExp(
  r'(?:\b(?:bal|balance|available|avail|avl|remaining|limit|saldo|kontostand'
  r'|solde|guthaben|disponible|disponibile)\b|υπόλοιπο|मौज्दात|बाँकी|ब्यालेन्स'
  r'|बैलेंस|शेष)(?:\s+in\s+(?:your\s+)?(?:a/c|acct|account))?(?:\s*(?:is|of|now|:|=|-|\.))*\s*$',
  caseSensitive: false,
);

/// "NPR 90 left", but not "NPR 90 Available balance: NPR 500".
final _balanceTail = RegExp(
  r'^[^\S\r\n]*(?:is\s+)?(?:(?:your|the)\s+)?(?:(?:available|current|new|remaining)\s+)?'
  r'(?:balance|bal\b|available|left\b|remaining)'
  '(?!\\s*(?:is|of|now)?\\s*[:=.\\-]?\\s*(?:$_markPattern)\\.?\\s*\\d)',
  caseSensitive: false,
);

/// The text with home money as "NPR 12.50", other money as "USD 12.50" and
/// balances dropped, which is all the SMS reader has to understand.
({String text, List<double> home, bool foreign}) _rewrite(
  String text,
  String currency,
) {
  final out = StringBuffer();
  final home = <double>[];
  var foreign = false;
  var at = 0;
  for (final m in _money(text, currency)) {
    final lead = text.substring(m.start < 30 ? 0 : m.start - 30, m.start);
    out.write(text.substring(at, m.start));
    at = m.end;
    if (_balanceLead.hasMatch(lead) ||
        _balanceTail.hasMatch(text.substring(m.end))) {
      out.write('balance');
      continue;
    }
    if (m.home) {
      home.add(m.value);
    } else {
      foreign = true;
    }
    out.write('${m.home ? 'NPR' : 'USD'} ${m.value.toStringAsFixed(2)}');
  }
  out.write(text.substring(at));
  return (text: out.toString(), home: home, foreign: foreign);
}

// What never made a payment, beyond what the SMS reader knows. All run on
// lower-cased text.

final _codeMore = RegExp(
  r'(?:\btan\b|código|codice|\bkod\b|κωδικός|ओटिपी|ओटीपी|कोड)[^.]{0,40}?\b\d{4,8}\b'
  r'|\b\d{4,8}\b[^.]{0,40}?(?:\btan\b|código|codice|κωδικός|ओटिपी|ओटीपी|कोड)',
);
final _failedMore = RegExp(
  r"\b(?:failed|declined|(?:didn't|did not) go through|unable to|was blocked"
  r"|has been blocked|wasn't (?:sent|paid|completed))\b"
  r'|refusé|abgelehnt|rechazad[oa]|rifiutat[oa]|recusad[oa]|απορρίφθηκε'
  r'|अस्वीकृत|असफल|विफल',
);
final _requestMore = RegExp(
  r'\b(?:is requesting|requests|requesting|has requested|request(?:ed)? for'
  r'|sent you an? (?:(?:money|payment) )?(?:request|invoice|bill)|asking you'
  r'|owes you|you owe|payment pending|is pending|upcoming|on (?:its|the) way'
  r'|being processed)\b'
  r"|\b(?:haven't|hasn't|have not|has not) (?:yet )?(?:paid|received|sent)\b"
  r'|\b(?:approve|confirm|authori[sz]e|verify)\b[^.?]{0,40}\b(?:payment|transaction|purchase|transfer)\b'
  r'|\bdid you (?:make|send|pay)\b'
  r'|\bwill be (?:credited|paid|sent|received|transferred|refunded|deposited)\b'
  r'|\b(?:renews|due) (?:on|today|tomorrow|in)\b'
  r'|\bminimum (?:payment|amount)\b|\bstatement is (?:ready|available|generated)\b'
  r'|\bbill\b[^.]{0,40}\b(?:generated|ready)\b',
);

/// A bill, a limit or someone's request, however finished it sounds.
final _notYetPaid = RegExp(
  r'\bcollect request\b|\bapprove or decline\b|\bbill\b[\s\S]{0,80}?\bdue by\b'
  r'|\b(?:mandate|autopay)\b(?:[^.]|\.\d){0,80}\b(?:registered|revoked|created|paused|set up)\b',
);
final _moved = RegExp(r'\b(?:debited|charged|paid|spent|deducted)\b');

/// Points are not money, even when "received".
final _points = RegExp(r'\bnpr [\d.]+ (?:reward |loyalty )?points\b');
final _paid = RegExp(
  r'\b(?:successful|successfully|you (?:paid|sent|received)|paid you|sent you npr'
  r'|has been (?:debited|credited|paid|sent))\b',
);
final _offerMore = RegExp(
  r'\b(?:off on|off your|flat npr|save up to|deals?|sale|voucher|coupon'
  r'|starting (?:at|from)|loan of|refer a friend|price drop)\b|\d\s?% off\b'
  r'|\bcashback on\b',
);

// Direction, where an app's wording differs from a bank's.

const _money1 = r'(?:(?:npr|usd) [\d.]+ )';
final _condition = RegExp(r'\bif\b[^.!?]*[.!?]?');
final _inWay = RegExp(
  r'\b(?:paid|sent|transferred|tipped) you\b(?! an? (?:request|invoice|reminder|message|code|bill))'
  '|\\b(?:paid|sent|transferred) ${_money1}to you\\b'
  r'|\bsent to you\b|\bpaid to you\b'
  r"|\byou(?:'ve|’ve| have)? (?:just )?(?:received|got)\b(?! an? (?:request|invoice|message))"
  r"|\b(?:you(?:'ve|’ve| have) been|got|you were) paid\b"
  r'|\blanded in\b'
  '|\\byou earned ${_money1}interest\\b'
  r'|\breceived by you\b'
  r'|\bpaid your (?:(?:money|payment) )?request\b'
  '|\\badded $_money1?to your\\b'
  '|\\b$_money1(?:has been )?added to your\\b',
);
final _outWay = RegExp(
  r"\byou(?:'ve|’ve| have)? (?:just )?(?:successfully )?(?:paid|sent|spent|transferred)\b(?! an? (?:request|invoice))"
  r'|\breceived by (?!you\b)'
  '|\\breceived $_money1?from you\\b'
  r'|(?<!\byou )(?<!\bhave )\breceived your (?:payment|money|transfer)\b'
  '|\\bpayment (?:of $_money1)?to\\b'
  '|\\b(?:paid|sent|transferred) ${_money1}to (?!you\\b)'
  r'|\bpayment to\b'
  '|\\breceived ${_money1}from your (?:[a-z]+ ){0,3}?(?:a/c|acct|account)\\b'
  r'|\byour (?:[a-z]+ )?(?:transaction|transfer)\b(?:[^.!?]|\.\d){0,100}?\bcredited to (?!your\b)'
  // "Acct 51 debited for NPR 180.00 on 10-Nov; GREEN HOTEL credited."
  '|\\bdebited (?:for|with|by) $_money1[^;.]{0,20}; ?(?:bal balance )?'
  r'(?!(?:your )?(?:acct|a/c|account)\b)[^;.]{2,40}? credited\b',
);

/// A card used somewhere is money out, unless it came back.
const _on = r'(?:[^.!?\n]|\.\d)';
final _cardUse = RegExp(
  '\\b(?:transaction|trx|txn|purchase)\\b$_on{0,80}?\\bat (?!your|our|the )[\\p{L}]'
  '|\\bmade an? ${_money1}transaction with\\b'
  '|\\bcard (?:purchase|transaction)\\b'
  '|\\bcard\\b$_on{0,60}?\\bused (?:at|for)\\b'
  '|\\busing (?:your )?(?:[a-z]+ ){0,3}card\\b$_on{0,40}?\\bat\\b'
  '|\\bat $_on{2,40}? on (?:your )?card ending\\b',
  unicode: true,
);
final _cameBack = RegExp(
  r'\b(?:refund|revers|credited|cash ?back|deposit|received|returned)',
);
final _cardUsed = RegExp(r'\bcard has been used (?:at|for)\b');

/// Somebody else paid, sent or got it, and it is not said to or from whom.
final _third = RegExp(
  r'([^\s.!?:,]+) (?:(?:has|have) )?(?:just )?(paid|sent|transferred|received) (?:npr|usd) ',
);
const _notWho = {
  'you', "you've", 'you’ve', 'i', 'successfully', 'been', 'was', 'is', //
  'amount', 'bill', 'payment', 'money', 'recharge', 'and', 'have', 'has',
};
final _unsureWay = RegExp(
  r'\b(?:salary|pension|dividend|interest)\b[^.]{0,40}\bpaid\b'
  '|\\bpayment (?:of $_money1)?from (?!your\\b|my\\b)'
  // A charge on a card, or in some apps only a request for money.
  r'|\bcharged you\b|\byou charged\b|\byou earned\b'
  r'|\bpayment received\b(?! (?:from|by)\b)'
  // Paying off a card or loan, as the app that sent it tells it.
  '|\\bpayment\\b$_on{0,80}?\\bcredited (?:to|towards) your (?:[a-z]+ ){0,4}?(?:card|loan)\\b',
);

/// Money that came back, or was sent by someone: the other words would be
/// read the wrong way round.
final _turned = RegExp(r'\b(?:was|has been|been) returned\b');
final _sentBy = RegExp(r'\bsent by (?!you\b)');

// Wallets often name the bank a payment was made from or landed in. Only
// money sent on to it, or loaded from it, is the owner's own on both sides.
const _yourBank =
    r'(?:your |my )(?:linked )?(?:[a-z]+ ){0,3}?bank\b(?: (?:account|a/c))?';
final _toOwnBank = RegExp(
  '\\b(?:sent|transferred|transfer|moved|withdrawn|withdrawal|withdrew|cash(?:ed)? ?out)\\b'
  '[^.!?]{0,20}?(?:npr [\\d.]+ )?(?:has been )?(?:to|into) $_yourBank'
  r'|\bbank withdraw(?:al)?\b|\bwithdrawn? to (?:your )?bank\b',
);
final _fromOwnBank = RegExp(
  '\\b(?:added|loaded|topped up|top ?up|transferred|received)\\b'
  '[^.!?]{0,40}?\\bfrom $_yourBank(?!(?: (?:account|a/c))? to (?!your |my ))'
  r'|\bloaded from (?:your )?bank\b',
);
final _paidFromBank = RegExp('\\bfrom $_yourBank', caseSensitive: false);
final _landedInBank = RegExp(
  '\\b(?:in|into|to) $_yourBank',
  caseSensitive: false,
);
final _gotIt = RegExp(
  r'\b(?:received|credited|refund(?:ed)?|(?:paid|sent) you)\b',
);

/// Own money between a wallet and a bank: true in, false out.
bool? _ownMove(String low) {
  if (_gotIt.hasMatch(low) && !_paidFromBank.hasMatch(low)) return null;
  if (_fromOwnBank.hasMatch(low)) return true;
  return _toOwnBank.hasMatch(low) ? false : null;
}

/// True = in, false = out, null = the usual rules decide. [unsure] wins over
/// them: the wording is one they would guess at.
({bool? income, bool unsure}) _way(String low) {
  if (_turned.hasMatch(low)) return (income: null, unsure: true);
  final into = _inWay.hasMatch(low);
  final out = _outWay.hasMatch(low);
  if (into && out) return (income: null, unsure: true);
  if (into || out) return (income: into, unsure: false);
  if (_cardUse.hasMatch(low) && !_cameBack.hasMatch(low)) {
    return (income: false, unsure: false);
  }
  final third = _third.allMatches(low).any((m) => !_notWho.contains(m[1]));
  final unsure = third || _sentBy.hasMatch(low) || _unsureWay.hasMatch(low);
  return (income: null, unsure: unsure);
}

// Names.

const _name = r"([\p{L}][\p{L}\p{M}0-9&'’\- ]{0,40}?)";
final _paidName = RegExp(
  '\\byou (?:paid|sent) (?!npr\\b|usd\\b)$_name (?=npr\\b)',
  caseSensitive: false,
  unicode: true,
);
final _paidMe = RegExp(
  '(?:^|[.!?:] )$_name (?:has )?(?:just )?(?:paid|sent|transferred) (?:you\\b|npr [\\d.]+ to you\\b)',
  caseSensitive: false,
  unicode: true,
);
final _shopAt = RegExp(
  r"\bat ([\p{L}][\p{L}\p{M}0-9&'’\- ]{1,30})",
  caseSensitive: false,
  unicode: true,
);

/// Where else a name stands when neither reader above has found one.
final _labelledName = RegExp(
  r'(?:^|[\n.;,]\s*)(?:merchant(?: name)?|at|location|payee|beneficiary|store|shop)\s*:\s*([^\n;]+)',
  caseSensitive: false,
);
final _paidPlaces = [
  RegExp(
    r'; ?(?:bal balance )?([^;.]{2,40}?) credited\b',
    caseSensitive: false,
  ),
  RegExp(r'\b(?:towards|trf to) ([^\n]+)', caseSensitive: false),
  RegExp(
    '\\bpaid\\b$_on{0,40}? via [^.\\n]{2,30}? for ([^\\n]+)',
    caseSensitive: false,
  ),
  RegExp(
    '\\b(?:spent|transaction|purchase|booking)\\b$_on{0,80}?\\bon '
    r'(?!(?:your|my|card|the|mon|tue|wed|thu|fri|sat|sun|jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\b)'
    r'([\p{L}][^\n]*)',
    caseSensitive: false,
    unicode: true,
  ),
];
final _rail = RegExp(
  r'^(?:neft|imps|rtgs|upi|ach|ecs|atm|refund|interest|reward|recurring|bill|loan|emi)\b',
  caseSensitive: false,
);

String _named(List<RegExp> places, String copy, String label) {
  for (final place in places) {
    for (final m in place.allMatches(copy)) {
      final name = _clean(cleanName(m[1]!.trim(), label), label);
      if (name.isNotEmpty && !_rail.hasMatch(name)) return name;
    }
  }
  return '';
}

final _moneyTail = RegExp(r'\s*\b(?:npr|usd)\b.*$', caseSensitive: false);
final _verbTail = RegExp(
  r'\s+(?:(?:has|have|was|is|been)\s+)*(?:credited|debited|received|paid|sent)$',
  caseSensitive: false,
);
final _notNameChars = RegExp(r'[^\p{L}0-9]', unicode: true);

/// Without money left in it, and never the app's own name.
String _clean(String name, String label) {
  final s = name.replaceAll(_moneyTail, '').replaceAll(_verbTail, '').trim();
  String letters(String x) => x.toLowerCase().replaceAll(_notNameChars, '');
  final a = letters(s), b = letters(label);
  if (a.isEmpty || (b.length >= 3 && (a.contains(b) || b.contains(a)))) {
    return '';
  }
  return const {'you', 'your', 'a', 'the', 'someone'}.contains(a) ? '' : s;
}

// Exact rules.

final _walletText = RegExp(
  r'^\s*(?:npr) [\d.]+ with \S.*$',
  caseSensitive: false,
);
const _sum = r'(?:npr|nrs|rs)\.? ?([\d,]+(?:\.\d{1,2})?)';
final _esewaDone = RegExp(
  '^your transaction of $_sum for (.+?) has been (successfully )?',
  caseSensitive: false,
);
final _esewaSent = RegExp(
  '^you have (?:successfully )?transferred $_sum to (.+?)'
  r"(?: in your e-?sewa account| from your e-?sewa account)?\.?\s*$",
  caseSensitive: false,
);
final _esewaGot = RegExp(
  '^you have (?:successfully )?received $_sum from (.+?) in your e-?sewa account',
  caseSensitive: false,
);
final _notPlain = RegExp(r'load|receive|refund|cashback|reversal|request');
final _phoneOrMask = RegExp(r'^[\d*Xx# +\-]{7,}$');
final _bankWord = RegExp(r'\bbank\b', caseSensitive: false);

/// "Dear Sita," before the message, and eSewa's "Thank you. eSewa." after it.
final _greeting = RegExp(
  r"^\s*(?:dear|hi|hello|hey|namaste)(?:\s+[\p{L}\p{M}.'’\-]+){0,4}\s*[,!]\s*",
  caseSensitive: false,
  unicode: true,
);
final _esewaBye = RegExp(
  r'\s*\bthank you[.!,]?\s*(?:team )?e-?sewa\.?\s*$',
  caseSensitive: false,
);

SmsCandidate? _readEsewa(
  String text,
  SmsCandidate Function({
    required double amount,
    required bool isIncome,
    String merchant,
    String note,
    MoneyKind kind,
    String other,
    String otherName,
    bool own,
    bool ask,
  })
  made,
) {
  double of(RegExpMatch m) => double.parse(m[1]!.replaceAll(',', ''));
  SmsCandidate own(double amount, bool isIncome) => made(
    amount: amount,
    isIncome: isIncome,
    kind: MoneyKind.load,
    otherName: 'Bank',
    own: true,
  );

  final done = _esewaDone.firstMatch(text);
  if (done != null) {
    final what = done[2]!.trim();
    final low = what.toLowerCase();
    if (low == 'bank withdraw' || low == 'bank transfer') {
      return own(of(done), false);
    }
    if (done[3] == null || _notPlain.hasMatch(low)) return null;
    return made(
      amount: of(done),
      isIncome: false,
      note: low.contains('fonepay') || low.contains('qr') ? '' : what,
    );
  }
  final got = _esewaGot.firstMatch(text);
  final m = got ?? _esewaSent.firstMatch(text);
  if (m == null) return null;
  final who = m[2]!.trim();
  if (who.toLowerCase().startsWith('your ') && _bankWord.hasMatch(who)) {
    return own(of(m), got != null);
  }
  // A bank that is not said to be the owner's is asked about.
  if (_bankWord.hasMatch(who)) {
    return made(
      amount: of(m),
      isIncome: got != null,
      kind: MoneyKind.transfer,
      otherName: who,
      ask: true,
    );
  }
  if (got == null && _phoneOrMask.hasMatch(who)) {
    return made(
      amount: of(m),
      isIncome: false,
      kind: MoneyKind.transfer,
      other: who
          .replaceAll(RegExp('[Xx#]'), '*')
          .replaceAll(RegExp(r'[ +\-]'), ''),
    );
  }
  return made(amount: of(m), isIncome: got != null, merchant: who);
}

final _devanagari = RegExp('[०-९]');
final _ends = RegExp(r'[.!?:।]$');

/// Reads one notification. [currency] is the code Dhadda is set to.
SmsReading readNotice({
  required String id,
  required String package,
  required String label,
  required String title,
  required String text,
  required int dateMs,
  required String currency,
}) {
  const nothing = SmsReading();
  final name = label.trim();
  final head = title.trim();
  final shown = head.isNotEmpty && head.toLowerCase() != name.toLowerCase();
  final body = shown ? '$head\n$text' : text;
  var said = text.replaceFirst(_greeting, '');
  if (package == _esewa) said = said.replaceFirst(_esewaBye, '');

  String digits(String s) =>
      s.replaceAllMapped(_devanagari, (m) => '${m[0]!.codeUnitAt(0) - 0x0966}');
  // eSewa is in Nepali rupees whatever "Rs" means where the phone is.
  final home = package == _esewa && currency != 'NPR' ? '' : currency;
  final top = _rewrite(shown ? digits(head) : '', home);
  final main = _rewrite(digits(said), home);
  final amounts = [...top.home, ...main.home];
  final foreign = top.foreign || main.foreign;
  if (amounts.isEmpty && !foreign) return nothing;

  final mode = package == _googleWallet || package == _samsungWallet
      ? 'card'
      : _eWallet.hasMatch('$package $name'.toLowerCase())
      ? 'ewallet'
      : 'bank';
  var copy = shown
      ? '${top.text}${_ends.hasMatch(top.text) ? '' : '.'} ${main.text}'
      : main.text;
  final ownWay = mode == 'ewallet' ? _ownMove(copy.toLowerCase()) : null;
  if (mode == 'ewallet' && ownWay == null) {
    // Which bank it was says nothing more, and would be read as a name.
    copy = copy.replaceAll(_paidFromBank, '');
    if (_gotIt.hasMatch(copy.toLowerCase())) {
      copy = copy.replaceAll(_landedInBank, '');
    }
  }
  SmsReading out(LeftOut why) => SmsReading(leftOut: why, source: name);
  // Listed senders are money senders, so their offers are listed too.
  final sender = name.length < 2 ? 'app' : name;
  final read = readSms(
    id: id,
    sender: sender,
    body: copy,
    dateMs: dateMs,
    allowedSenders: [sender],
  );
  final low = copy.toLowerCase();
  final used = _cardUsed.hasMatch(low);
  if (read.leftOut case final why?
      when why != LeftOut.otherCurrency && !(used && why == LeftOut.offer)) {
    return out(why);
  }
  if (amounts.isEmpty) return out(LeftOut.otherCurrency);
  if (_codeMore.hasMatch(low)) return out(LeftOut.code);
  if (_failedMore.hasMatch(low)) return out(LeftOut.failed);
  if (_requestMore.hasMatch(low) && !_paid.hasMatch(low)) {
    return out(LeftOut.request);
  }
  if (_notYetPaid.hasMatch(low) && !_moved.hasMatch(low)) {
    return out(LeftOut.request);
  }
  if (_points.hasMatch(low) ||
      _offerMore.hasMatch(low) && !_paid.hasMatch(low)) {
    return out(LeftOut.offer);
  }

  SmsCandidate made({
    required double amount,
    required bool isIncome,
    String merchant = '',
    String note = '',
    String reference = '',
    double charge = 0,
    MoneyKind kind = MoneyKind.payment,
    String other = '',
    String otherName = '',
    bool own = false,
    bool ask = false,
    bool clear = true,
    bool askWay = false,
    bool twoSums = false,
  }) => SmsCandidate(
    id: id,
    sender: package,
    source: name,
    body: body,
    date: DateTime.fromMillisecondsSinceEpoch(dateMs),
    amount: amount,
    isIncome: isIncome,
    merchant: merchant,
    mode: mode,
    note: note,
    reference: reference,
    charge: charge,
    kind: kind,
    other: other,
    otherName: otherName,
    own: own,
    ask: ask,
    clear: clear,
    askWay: askWay,
    twoSums: twoSums,
  );
  SmsReading found(SmsCandidate c) => SmsReading(candidate: c, source: name);

  if (package == _googleWallet &&
      main.home.length == 1 &&
      _walletText.hasMatch(main.text)) {
    final shop = _clean(shown ? head : '', name);
    return found(
      made(amount: main.home.single, isIncome: false, merchant: shop),
    );
  }
  if (package == _esewa) {
    final exact = _readEsewa(digits(said).trim(), made);
    if (exact != null && home.isNotEmpty) return found(exact);
  }

  final c = read.candidate;
  final two = amounts.toSet().length > 1;
  final plain = low.replaceAll(_condition, ' ');
  final way = ownWay == null ? _way(plain) : (income: ownWay, unsure: false);
  final amount = c?.amount ?? amounts.first;

  if (way.unsure || (way.income == null && (c == null || !c.clear))) {
    return found(
      made(
        amount: amount,
        isIncome: false,
        merchant: _clean(
          c?.merchant ?? _shopAt.firstMatch(copy)?[1] ?? '',
          name,
        ),
        charge: c?.charge ?? 0,
        clear: false,
        askWay: true,
        twoSums: two,
      ),
    );
  }

  final isIncome = way.income ?? c!.isIncome;
  // "Location: X" says it outright, and comes before any guess.
  var merchant = _named([_labelledName], copy, name);
  if (merchant.isEmpty) {
    merchant = _clean(
      (isIncome ? _paidMe : _paidName).firstMatch(copy)?[1] ??
          // Read for the other direction, the name would be the wrong side.
          (c != null && c.isIncome == isIncome ? c.merchant : ''),
      name,
    );
  }
  if (merchant.isEmpty && (c == null || c.isIncome != isIncome)) {
    // The SMS reader found no verb it knows, or read it the other way round;
    // "from X" still names the side.
    final side = RegExp(
      isIncome
          ? r'\bfrom ([\p{L}][\p{L}\p{M} ]{0,30})'
          : r'\bto ([\p{L}][\p{L}\p{M} ]{0,30})',
      caseSensitive: false,
      unicode: true,
    ).firstMatch(copy)?[1];
    merchant = _clean(cleanName(side ?? '', name), name);
  }
  if (merchant.isEmpty && !isIncome) merchant = _named(_paidPlaces, copy, name);

  var kind = c?.kind ?? MoneyKind.payment;
  var otherName = c?.otherName ?? '';
  var other = c?.other ?? '';
  final own = ownWay != null;
  var ask = false;
  if (own) {
    kind = MoneyKind.load;
    otherName = 'Bank';
    other = '';
    merchant = '';
  } else if (_bankWord.hasMatch(merchant)) {
    kind = MoneyKind.transfer;
    otherName = merchant;
    merchant = '';
    ask = true;
  } else if (kind == MoneyKind.transfer && merchant.isNotEmpty) {
    // A named person is a payment, never one side of the owner's own move.
    kind = MoneyKind.payment;
  }
  return found(
    made(
      amount: amount,
      isIncome: isIncome,
      merchant: merchant,
      note: merchant.isEmpty ? '' : c?.note ?? '',
      reference: c?.reference ?? '',
      charge: c?.charge ?? 0,
      kind: kind,
      other: other,
      otherName: otherName,
      own: own,
      ask: ask,
      clear: way.income == null ? c!.clear : !two,
    ),
  );
}

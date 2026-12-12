// The amount box's little calculator: pure text -> answer, no Flutter.
//
// The box holds either one number ("1,250.50") or a sum such as
// "250 + 120 + 85" or "1,250 ÷ 3". The answer is exact: every number is read
// as a fraction (digits over a power of ten), the arithmetic is done on
// BigInt fractions, × and ÷ bind tighter than + and −, and only the final
// answer is rounded, to two decimals, half up (1250 ÷ 3 = 416.67,
// 0.1 + 0.2 = 0.30).
import 'format.dart';

/// The four operators as the box shows them.
const String kOpPlus = '+';
const String kOpMinus = '−';
const String kOpTimes = '×';
const String kOpDivide = '÷';
const List<String> kCalcOperators = [kOpPlus, kOpMinus, kOpTimes, kOpDivide];

/// Largest answer kept: 12 whole digits and two decimals, as typing allows.
const int _maxCents = 99999999999999;

/// Why a sum has no usable answer.
enum CalcIssue { empty, unfinished, divideByZero, notPositive, tooLarge }

class CalcResult {
  const CalcResult.value(int this.cents) : issue = null;
  const CalcResult.issue(CalcIssue this.issue) : cents = null;

  /// The answer in whole paisa, or null when there is none.
  final int? cents;
  final CalcIssue? issue;

  bool get ok => cents != null;

  /// The answer in currency units (exact to the paisa), or null.
  double? get amount => cents == null ? null : cents! / 100.0;
}

/// The operator [ch] stands for, or null. Accepts what a phone keyboard can
/// send (`+ - * /`) as well as the box's own `− × ÷`.
String? operatorOf(String ch) {
  switch (ch) {
    case '+':
      return kOpPlus;
    case '-':
    case '−':
    case '–':
      return kOpMinus;
    case '*':
    case '×':
    case '✕':
      return kOpTimes;
    case '/':
    case '÷':
      return kOpDivide;
  }
  return null;
}

/// True when [text] holds an operator, i.e. it is a sum and not one number.
bool hasOperator(String text) {
  for (final ch in text.split('')) {
    if (operatorOf(ch) != null) return true;
  }
  return false;
}

class _Frac {
  const _Frac(this.n, this.d);
  final BigInt n;
  final BigInt d;

  _Frac norm() {
    var a = n.abs();
    var b = d;
    while (b != BigInt.zero) {
      final t = a % b;
      a = b;
      b = t;
    }
    if (a == BigInt.zero || a == BigInt.one) return this;
    return _Frac(n ~/ a, d ~/ a);
  }

  _Frac operator +(_Frac o) => _Frac(n * o.d + o.n * d, d * o.d).norm();
  _Frac operator -(_Frac o) => _Frac(n * o.d - o.n * d, d * o.d).norm();
  _Frac operator *(_Frac o) => _Frac(n * o.n, d * o.d).norm();
  _Frac div(_Frac o) {
    final sign = o.n.isNegative ? BigInt.from(-1) : BigInt.one;
    return _Frac(n * o.d * sign, d * o.n.abs()).norm();
  }
}

/// One typed number ("1,250.5", "12.") as an exact fraction; null when it has
/// no digits.
_Frac? _number(String raw) {
  final s = raw.replaceAll(',', '').replaceAll(' ', '');
  if (s.isEmpty) return null;
  final parts = s.split('.');
  if (parts.length > 2) return null;
  final whole = parts[0];
  final fraction = parts.length == 2 ? parts[1] : '';
  final digits = '$whole$fraction';
  if (digits.isEmpty || !RegExp(r'^\d+$').hasMatch(digits)) return null;
  return _Frac(BigInt.parse(digits), BigInt.from(10).pow(fraction.length));
}

/// Splits [text] into numbers and operators. Null when a number is missing
/// (an operator at the end, or two numbers with nothing between them).
({List<_Frac> numbers, List<String> ops})? _tokens(String text) {
  final numbers = <_Frac>[];
  final ops = <String>[];
  final buf = StringBuffer();
  for (final ch in text.split('')) {
    final op = operatorOf(ch);
    if (op == null) {
      buf.write(ch);
      continue;
    }
    final n = _number(buf.toString());
    if (n == null) return null;
    numbers.add(n);
    ops.add(op);
    buf.clear();
  }
  final last = _number(buf.toString());
  if (last == null) return null;
  numbers.add(last);
  return (numbers: numbers, ops: ops);
}

/// The exact answer of [text] in whole paisa, or the reason there is none.
CalcResult evaluateAmount(String text) {
  if (text.trim().isEmpty) return const CalcResult.issue(CalcIssue.empty);
  final t = _tokens(text);
  if (t == null) return const CalcResult.issue(CalcIssue.unfinished);
  // × and ÷ first, left to right.
  final terms = <_Frac>[t.numbers.first];
  final signs = <String>[kOpPlus];
  for (var i = 0; i < t.ops.length; i++) {
    final op = t.ops[i];
    final next = t.numbers[i + 1];
    if (op == kOpTimes) {
      terms[terms.length - 1] = terms.last * next;
    } else if (op == kOpDivide) {
      if (next.n == BigInt.zero) {
        return const CalcResult.issue(CalcIssue.divideByZero);
      }
      terms[terms.length - 1] = terms.last.div(next);
    } else {
      terms.add(next);
      signs.add(op);
    }
  }
  var sum = terms.first;
  for (var i = 1; i < terms.length; i++) {
    sum = signs[i] == kOpPlus ? sum + terms[i] : sum - terms[i];
  }
  if (sum.n <= BigInt.zero) {
    return const CalcResult.issue(CalcIssue.notPositive);
  }
  // Half up, to two decimals: floor(n * 100 / d + 1/2).
  final cents = (sum.n * BigInt.from(200) + sum.d) ~/ (sum.d * BigInt.two);
  if (cents <= BigInt.zero) {
    return const CalcResult.issue(CalcIssue.notPositive);
  }
  if (cents > BigInt.from(_maxCents)) {
    return const CalcResult.issue(CalcIssue.tooLarge);
  }
  return CalcResult.value(cents.toInt());
}

/// What the amount box holds, as an amount: the one number, or the answer of
/// the sum. Null when it is empty, unfinished or invalid. Every reader of the
/// box's text goes through this, so a sum never reads as null or wrong.
/// [parseAmount] itself stays strict for SMS, import and the like.
double? readAmount(String text) {
  if (!hasOperator(text)) return parseAmount(text);
  return evaluateAmount(text).amount;
}

/// The text that replaces a valid sum when "=" is pressed, or null.
String? answerText(String text) {
  final r = evaluateAmount(text);
  return r.ok ? amountInputText(r.amount!) : null;
}

/// Longest text the box keeps.
const int kMaxExpressionLength = 120;

/// Formats typed or pasted [raw] for the box: each number follows the amount
/// rule ([formatAmountInput]: grouped, dot kept, two decimals) and the
/// operators sit between spaces ("250 + 120 + 85"). An operator right after
/// an operator replaces it; an operator with no number before it is dropped.
/// A trailing operator is kept ("250 + ") so the sum can go on.
String formatAmountExpression(String raw) {
  final out = StringBuffer();
  var segment = StringBuffer();
  String? pending;
  var started = false;

  void flush() {
    final number = formatAmountInput(segment.toString());
    segment = StringBuffer();
    if (number.isEmpty) return;
    if (started && pending != null) out.write(' $pending ');
    out.write(number);
    started = true;
    pending = null;
  }

  for (final ch in raw.split('')) {
    final op = operatorOf(ch);
    if (op == null) {
      segment.write(ch);
      continue;
    }
    flush();
    // An operator needs a number before it; one right after another replaces
    // it.
    if (!started) continue;
    pending = op;
  }
  flush();
  var text = out.toString();
  if (started && pending != null) text = '$text $pending ';
  if (text.length > kMaxExpressionLength) {
    text = text.substring(0, kMaxExpressionLength).trimRight();
    return formatAmountExpression(text);
  }
  return text;
}

/// [formatted] with its last character removed, the way backspace should read:
/// a trailing " + " goes in one step, and nothing odd is left behind.
String dropLastOfExpression(String formatted) {
  if (formatted.endsWith(' ') && formatted.length >= 3) {
    return formatAmountExpression(formatted.substring(0, formatted.length - 3));
  }
  if (formatted.isEmpty) return formatted;
  return formatAmountExpression(
    formatted.substring(0, formatted.length - 1),
  );
}

import 'package:intl/intl.dart';

import 'app_dates.dart';
import 'money_math.dart';

export 'models.dart';
export 'money_math.dart';

/// Display currency symbol. The store sets it at startup and whenever the
/// user picks another currency, so every money() call follows along.
String _displaySymbol = 'रू';
void setDisplaySymbol(String s) {
  if (s.isNotEmpty) _displaySymbol = s;
}

// Cached formatters: NumberFormat construction is expensive and money()
// runs per list row, so one instance per symbol is kept for good.
final _fmtCache = <String, NumberFormat>{};
final _fmtCache2 = <String, NumberFormat>{};
final _numberFmt = NumberFormat.decimalPatternDigits(decimalDigits: 0);
final _numberFmt2 = NumberFormat.decimalPatternDigits(decimalDigits: 2);

/// The plain grouped number, without a currency symbol. Whole amounts have no
/// decimals (900), every other amount exactly two (99.50), decided on the
/// value rounded to the paisa. Used by widgets that style the symbol
/// separately from the digits (Quiet Ledger hero/stat type).
String moneyNumber(double v) {
  final cents = moneyCents(v);
  if (cents == 0) return '0';
  final r = cents / 100.0;
  return cents % 100 == 0 ? _numberFmt.format(r) : _numberFmt2.format(r);
}

/// The active display symbol without any digits.
String displaySymbol([String? symbol]) =>
    (symbol == null || symbol.isEmpty) ? _displaySymbol : symbol;

String money(double v, [String? symbol]) {
  final sym = displaySymbol(symbol);
  final cents = moneyCents(v);
  final whole = cents % 100 == 0;
  final cache = whole ? _fmtCache : _fmtCache2;
  var f = cache[sym];
  f ??= cache[sym] = NumberFormat.currency(
    symbol: '$sym ',
    decimalDigits: whole ? 0 : 2,
  );
  return f.format(cents == 0 ? 0.0 : cents / 100.0);
}

/// Text for an amount field that edits [v]: grouped, no decimals when whole,
/// exactly two otherwise. [formatAmountInput] leaves it unchanged.
String amountInputText(double v) => moneyNumber(v.abs());

/// Keeps what an amount field accepts: digits, one decimal point and at most
/// two decimals. Commas are grouping marks and are dropped (a comma is never a
/// decimal mark); every other character, including a currency symbol, a
/// space or a minus sign, is dropped. The dot is kept as soon as it is typed
/// (`12.`); a leading dot becomes `0.`; leading zeros collapse (`007` is `7`);
/// a second dot is ignored, and so is a dot followed by a space or a letter
/// (the dot of "Rs." in pasted text). At most 12 whole digits. The integer part is
/// grouped with thousands separators. Safe to feed to [parseAmount].
String formatAmountInput(String raw) {
  final whole = StringBuffer();
  final fraction = StringBuffer();
  var hasDot = false;
  final units = raw.runes.toList();
  for (var i = 0; i < units.length; i++) {
    final unit = units[i];
    if (unit >= 0x30 && unit <= 0x39) {
      final c = String.fromCharCode(unit);
      if (hasDot) {
        if (fraction.length < 2) fraction.write(c);
      } else {
        whole.write(c);
      }
    } else if (unit == 0x2E) {
      // A dot is the decimal point only before a digit or at the very end
      // (just typed); the dot of "Rs." in pasted text is not.
      final last = i == units.length - 1;
      final beforeDigit =
          !last && units[i + 1] >= 0x30 && units[i + 1] <= 0x39;
      if (last || beforeDigit) hasDot = true;
    }
  }
  var w = whole.toString().replaceFirst(RegExp(r'^0+'), '');
  if (w.length > 12) w = w.substring(0, 12);
  if (w.isEmpty && (whole.isNotEmpty || hasDot)) w = '0';
  final grouped = StringBuffer();
  for (var i = 0; i < w.length; i++) {
    if (i > 0 && (w.length - i) % 3 == 0) grouped.write(',');
    grouped.write(w[i]);
  }
  final result = grouped.toString();
  if (!hasDot) return result;
  return '$result.${fraction.toString()}';
}

/// Placeholder for the hide-balance eye. Keeps the active currency symbol
/// visible (never hard-coded) and replaces the digits with four dots.
String hiddenMoney([String? symbol]) {
  final sym = (symbol == null || symbol.isEmpty) ? _displaySymbol : symbol;
  return '$sym \u2022\u2022\u2022\u2022';
}

/// [money] of [v], or the masked placeholder while the hide-amounts eye is on.
/// Every figure on every screen goes through this so the eye is complete; the
/// sign (+ or minus) stays with the caller.
String moneyOrHidden(double v, bool hidden, [String? symbol]) =>
    hidden ? hiddenMoney(symbol) : money(v, symbol);

/// Strict cash parser: digits with optional thousand-commas and up to
/// 2 decimals; a trailing dot (`12.`) counts as no decimals. Returns null for
/// anything else (letters, signs, etc.) and for zero.
double? parseAmount(String raw) {
  final s = raw.trim().replaceAll(',', '').replaceAll(' ', '');
  if (s.isEmpty) return null;
  if (!RegExp(r'^\d+(\.\d{0,2})?$').hasMatch(s)) return null;
  final v = double.tryParse(s.endsWith('.') ? s.substring(0, s.length - 1) : s);
  if (v == null || v <= 0) return null;
  return v;
}

/// All screens use these, so AD keeps the exact Round 1 output while BS mode
/// follows the active calendar system set by the store.
String dayStr(DateTime d) => appDayStr(d);
String monthStr(DateTime m) => appMonthStr(m);

/// Daypart for the home greeting. Pure and unit-tested.
String daypartFor(DateTime t) {
  final h = t.hour;
  if (h >= 21 || h < 5) return 'night';
  if (h < 12) return 'morning';
  if (h < 17) return 'afternoon';
  return 'evening';
}

/// "Good evening, Ram" - or just "Good evening" when nameless.
String homeGreeting(String name, DateTime now) {
  final daypart = daypartFor(now);
  final n = name.trim();
  return n.isEmpty ? 'Good $daypart' : 'Good $daypart, $n';
}

/// "Good afternoon · Personal" for Home's header. The active account name
/// makes it explicit which books are showing. Pure and unit-tested.
String homeAccountGreeting(String accountName, DateTime now) {
  final daypart = daypartFor(now);
  final n = accountName.trim();
  return n.isEmpty ? 'Good $daypart' : 'Good $daypart · $n';
}

/// How an entry was paid, in words. Never the account it belongs to.
String paymentModeLabel(String mode) => switch (mode) {
  'bank' => 'Bank',
  'card' => 'Card',
  'ewallet' || 'wallet' => 'E-wallet',
  _ => 'Cash',
};

/// "8%". Past three digits the exact figure says nothing more: "999%+".
String percentText(int percent) => percent > 999 ? '999%+' : '$percent%';

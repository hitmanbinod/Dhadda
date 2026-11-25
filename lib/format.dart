import 'package:intl/intl.dart';

import 'app_dates.dart';

export 'models.dart';

/// Display currency symbol. The store sets it at startup and whenever the
/// user picks another currency, so every money() call follows along.
String _displaySymbol = 'रू';
void setDisplaySymbol(String s) {
  if (s.isNotEmpty) _displaySymbol = s;
}

// Cached formatters: NumberFormat construction is expensive and money()
// runs per list row, so one instance per symbol is kept for good.
final _fmtCache = <String, NumberFormat>{};
final _numberFmt = NumberFormat.decimalPatternDigits(decimalDigits: 0);

/// The plain grouped number, without a currency symbol. Used by widgets that
/// style the symbol separately from the digits (Quiet Ledger hero/stat type).
String moneyNumber(double v) => _numberFmt.format(v);

/// The active display symbol without any digits.
String displaySymbol([String? symbol]) =>
    (symbol == null || symbol.isEmpty) ? _displaySymbol : symbol;

String money(double v, [String? symbol]) {
  final sym = displaySymbol(symbol);
  var f = _fmtCache[sym];
  f ??= _fmtCache[sym] = NumberFormat.currency(
    symbol: '$sym ',
    decimalDigits: 0,
  );
  return f.format(v);
}

/// Placeholder for the hide-balance eye. Keeps the active currency symbol
/// visible (never hard-coded) and replaces the digits with four dots.
String hiddenMoney([String? symbol]) {
  final sym = (symbol == null || symbol.isEmpty) ? _displaySymbol : symbol;
  return '$sym \u2022\u2022\u2022\u2022';
}

/// Strict cash parser: digits with optional thousand-commas and up to
/// 2 decimals. Returns null for anything else (letters, signs, etc.).
double? parseAmount(String raw) {
  final s = raw.trim().replaceAll(',', '').replaceAll(' ', '');
  if (s.isEmpty) return null;
  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(s)) return null;
  final v = double.tryParse(s);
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

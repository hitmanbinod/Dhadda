// Money arithmetic exact to the paisa. Amounts are stored as doubles; every
// sum, comparison and share goes through these so nothing drifts.

/// The value in whole paisa (hundredths), rounded half away from zero. A
/// tiny nudge keeps binary noise such as 1.005 * 100 = 100.49999999999999 from
/// rounding the wrong way. Every sum, comparison and display of money goes
/// through this so totals are exact to the paisa.
int moneyCents(double v) {
  final scaled = v * 100;
  return (scaled + (scaled >= 0 ? 1e-6 : -1e-6)).round();
}

/// [v] snapped to the paisa grid (0.1 + 0.2 becomes 0.3). Never returns -0.
double roundMoney(double v) {
  final cents = moneyCents(v);
  return cents == 0 ? 0.0 : cents / 100.0;
}

/// True when [v], rounded to the paisa, has no paisa part.
bool isWholeMoney(double v) => moneyCents(v) % 100 == 0;

/// True when two amounts are the same to the paisa.
bool sameMoney(double a, double b) => moneyCents(a) == moneyCents(b);

/// Machine-readable amount for exports: whole amounts have no decimals,
/// others exactly two, no grouping and no symbol (12, 99.50).
String plainMoney(double v) {
  final cents = moneyCents(v);
  if (cents == 0) return '0';
  final abs = cents.abs();
  final sign = cents < 0 ? '-' : '';
  final frac = (abs % 100).toString().padLeft(2, '0');
  return abs % 100 == 0 ? '$sign${abs ~/ 100}' : '$sign${abs ~/ 100}.$frac';
}

/// Sum of [values] exact to the paisa (added as whole paisa, so no drift).
double sumMoney(Iterable<double> values) {
  var cents = 0;
  for (final v in values) {
    cents += moneyCents(v);
  }
  return cents / 100.0;
}

/// Splits [total] into [parts] shares that add up to it exactly, to the
/// paisa. The leftover paisa go one each to the first shares, so the result
/// is deterministic.
List<double> splitMoney(double total, int parts) {
  if (parts <= 0) return const [];
  final cents = moneyCents(total);
  final base = cents ~/ parts;
  final extra = cents - base * parts;
  return [for (var i = 0; i < parts; i++) (base + (i < extra ? 1 : 0)) / 100.0];
}

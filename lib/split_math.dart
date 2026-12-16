// Maths for "Split with": every figure is exact to the paisa through
// money_math.dart.
import 'money_math.dart';

/// The parts of an equal split: one amount per other person, in the order
/// the people were added, then what you keep.
class EqualSplit {
  final List<double> people;
  final double you;
  const EqualSplit(this.people, this.you);
}

/// [total] shared equally between [people] other people and you (you are one
/// share). Leftover paisa go to the first people, so you take the last (and
/// smallest) share and the parts always add up to [total] exactly.
EqualSplit equalSplit(double total, int people) {
  if (people <= 0) return EqualSplit(const [], roundMoney(total));
  final shares = splitMoney(total, people + 1);
  return EqualSplit(shares.sublist(0, people), shares.last);
}

/// What is left for you after the other people's [amounts] (can be negative).
double yourPart(double total, Iterable<double> amounts) =>
    roundMoney(total - sumMoney(amounts));

/// A by-amount split is valid when at least one person is given, every part
/// is above zero, and your part is not negative.
bool splitIsValid(double total, List<double> amounts) =>
    amounts.isNotEmpty &&
    amounts.every((a) => moneyCents(a) > 0) &&
    moneyCents(yourPart(total, amounts)) >= 0;

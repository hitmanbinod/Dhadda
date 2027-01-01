// How one group expense is divided: the choices made on the split sheet, the
// shares they give and whether they cover the whole bill.
import 'groups.dart';
import 'money_math.dart';

/// A typed value or share count is kept per member id. A member without a
/// typed amount or percentage is blank and shares what is left equally.
class GroupSplit {
  const GroupSplit({
    this.method = kSplitEqual,
    this.leftOut = const {},
    this.amounts = const {},
    this.percents = const {},
    this.weights = const {},
  });

  /// One of [kSplitEqual], [kSplitExact], [kSplitPercent], [kSplitShares].
  final String method;

  /// Who does not take part in an equal split.
  final Set<String> leftOut;
  final Map<String, double> amounts;
  final Map<String, double> percents;

  /// Share counts; a member not listed takes one.
  final Map<String, int> weights;

  /// The choices that gave [expense] its shares. Whoever was not part of it
  /// gets a typed 0, so a later change never pulls them in.
  factory GroupSplit.of(GroupExpense expense, List<GroupMember> members) {
    final shares = {for (final s in expense.shares) s.memberId: s};
    final others = {
      for (final m in members)
        if (!shares.containsKey(m.id)) m.id,
    };
    switch (expense.splitMethod) {
      case kSplitExact:
        return GroupSplit(
          method: kSplitExact,
          amounts: {
            for (final id in others) id: 0,
            for (final s in shares.values) s.memberId: s.amount,
          },
        );
      case kSplitPercent when expense.total > 0:
        return GroupSplit(
          method: kSplitPercent,
          percents: {
            for (final id in others) id: 0,
            for (final s in shares.values)
              s.memberId: double.parse(
                (s.amount * 100 / expense.total).toStringAsFixed(6),
              ),
          },
        );
      case kSplitShares:
        return GroupSplit(
          method: kSplitShares,
          weights: {
            for (final id in others) id: 0,
            for (final s in shares.values) s.memberId: s.weight,
          },
        );
      default:
        return GroupSplit(leftOut: others);
    }
  }

  int weightOf(String memberId) => weights[memberId] ?? 1;

  Iterable<String> _in(List<GroupMember> members) =>
      members.map((m) => m.id).where((id) => !leftOut.contains(id));

  /// The typed values in use, for the members of this group only.
  Map<String, double> _typed(List<GroupMember> members) {
    final values = method == kSplitPercent ? percents : amounts;
    return {for (final m in members) m.id: ?values[m.id]};
  }

  /// Each person's share. Nobody with nothing to pay is listed.
  Map<String, double> shares(
    double total,
    List<GroupMember> members,
    String payerId,
  ) {
    switch (method) {
      case kSplitExact:
        return splitByAmounts(
          total,
          _typed(members),
          [for (final m in members) m.id],
          payerId,
        );
      case kSplitPercent:
        final typed = _typed(members);
        final blank = members.length - typed.length;
        final left = 100 - typed.values.fold<double>(0, (a, v) => a + v);
        final each = blank == 0 || left <= 0 ? 0.0 : left / blank;
        return splitByPercent(
          total,
          {for (final m in members) m.id: typed[m.id] ?? each},
          payerId,
        );
      case kSplitShares:
        return splitByShares(
          total,
          {for (final m in members) m.id: weightOf(m.id)},
          payerId,
        );
      default:
        return splitEqually(total, _in(members).toList(), payerId);
    }
  }

  /// Why this cannot be saved, or null. [total] is null until it is typed.
  String? problem(
    double? total,
    List<GroupMember> members,
    String Function(double) money,
  ) {
    switch (method) {
      case kSplitExact:
        if (total == null) return 'Enter the bill\'s amount first.';
        final left = roundMoney(total - sumMoney(_typed(members).values));
        if (left < -kGroupEpsilon) return '${money(-left)} more than the bill';
        if (left > kGroupEpsilon && _typed(members).length == members.length) {
          return '${money(left)} still to assign';
        }
      case kSplitPercent:
        final typed = _typed(members);
        final left = roundMoney(
          100 - typed.values.fold<double>(0, (a, v) => a + v),
        );
        if (left < -kGroupEpsilon) return '${_plain(-left)}% more than 100%';
        if (left > kGroupEpsilon && typed.length == members.length) {
          return '${_plain(left)}% still to assign';
        }
      case kSplitShares:
        if (members.every((m) => weightOf(m.id) == 0)) {
          return 'Give at least one share.';
        }
      default:
        if (_in(members).isEmpty) return 'Choose at least one person.';
    }
    return null;
  }

  /// One line that says how a valid split works out.
  String summary(
    double? total,
    List<GroupMember> members,
    String Function(double) money,
  ) {
    String each(double value, int n) =>
        total == null ? _people(n) : '${money(value / n)} each · ${_people(n)}';
    switch (method) {
      case kSplitExact:
      case kSplitPercent:
        final typed = _typed(members);
        final blank = members.length - typed.length;
        if (typed.isEmpty) return each(total ?? 0, blank);
        final percent = method == kSplitPercent;
        final left = roundMoney(
          percent
              ? 100 - typed.values.fold<double>(0, (a, v) => a + v)
              : (total ?? 0) - sumMoney(typed.values),
        );
        if (blank == 0 || left <= kGroupEpsilon) return 'All assigned';
        String show(double v) => percent ? '${_plain(v)}%' : money(v);
        return '${show(left)} left, ${show(left / blank)} each';
      case kSplitShares:
        final n = members.fold<int>(0, (a, m) => a + weightOf(m.id));
        final shares = '$n ${n == 1 ? 'share' : 'shares'}';
        return total == null ? shares : '${money(total / n)} per share · $shares';
      default:
        return each(total ?? 0, _in(members).length);
    }
  }

  /// "Equally · 4 people": the split in the expense form's row.
  String label(double? total, List<GroupMember> members, String payerId) {
    final n = switch (method) {
      kSplitEqual => _in(members).length,
      kSplitShares => members.where((m) => weightOf(m.id) > 0).length,
      _ => shares(total ?? 100, members, payerId).length,
    };
    final how = switch (method) {
      kSplitExact => 'By amount',
      kSplitPercent => 'By percent',
      kSplitShares => 'By shares',
      _ => 'Equally',
    };
    return '$how · ${_people(n)}';
  }

  static String _people(int n) => '$n ${n == 1 ? 'person' : 'people'}';

  /// 12.5 rather than 12.50, and 33.33 rather than a long tail.
  static String _plain(double v) =>
      v.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
}

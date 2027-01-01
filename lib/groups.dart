// Local group bills ("Part 2"). Groups are phone-local: members are plain
// names, never accounts or identities, and group money never enters the
// app's expense totals, charts or sync revisions.
import 'dart:convert';

import 'money_math.dart';

const kSplitEqual = 'equal';
const kSplitExact = 'exact';
const kSplitPercent = 'percent';
const kSplitShares = 'shares';

/// Built-in group type ids. A group stores the id of its type; '' (groups
/// made before types existed) and a deleted type's id draw as [kGroupOther].
const kGroupTrip = 'trip';
const kGroupHome = 'home';
const kGroupCouple = 'couple';
const kGroupOther = 'other';

/// A type of group, like a category for entries: the owner can add, edit,
/// delete and reorder them. [kGroupOther] always stays.
class GroupKind {
  final String id;
  final String name;

  /// Material code point, or 0 for a built-in type's own icon.
  final int icon;
  final int color;

  /// Drawn instead of the icon when not empty.
  final String emoji;

  const GroupKind({
    required this.id,
    required this.name,
    required this.color,
    this.icon = 0,
    this.emoji = '',
  });

  GroupKind copyWith({String? name, int? icon, int? color, String? emoji}) =>
      GroupKind(
        id: id,
        name: name ?? this.name,
        icon: icon ?? this.icon,
        color: color ?? this.color,
        emoji: emoji ?? this.emoji,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'color': color,
    if (icon != 0) 'icon': icon,
    if (emoji.isNotEmpty) 'emoji': emoji,
  };

  factory GroupKind.fromJson(Map<String, dynamic> json) => GroupKind(
    id: '${json['id'] ?? ''}',
    name: '${json['name'] ?? ''}',
    color: json['color'] is int ? json['color'] as int : 0xFF607D8B,
    icon: json['icon'] is int ? json['icon'] as int : 0,
    emoji: '${json['emoji'] ?? ''}',
  );
}

const kOtherGroupKind = GroupKind(
  id: kGroupOther,
  name: 'Other',
  color: 0xFF607D8B,
);

/// What a new install offers. Colours are from [kColorChoices].
const kDefaultGroupKinds = [
  GroupKind(id: kGroupTrip, name: 'Trip', color: 0xFF1565C0),
  GroupKind(id: kGroupHome, name: 'Home', color: 0xFF2E7D32),
  GroupKind(id: kGroupCouple, name: 'Couple', color: 0xFFC2185B),
  GroupKind(id: 'family', name: 'Family', color: 0xFFEF6C00),
  GroupKind(id: 'friends', name: 'Friends', color: 0xFF009688),
  GroupKind(id: 'office', name: 'Office', color: 0xFF3949AB),
  GroupKind(id: 'party', name: 'Party', color: 0xFF6A1B9A),
  kOtherGroupKind,
];

/// Reads a stored list. Anything unreadable or empty gives [], which means
/// the defaults; a stored list always keeps [kGroupOther].
List<GroupKind> decodeGroupKinds(Object? raw) {
  if (raw is String) {
    try {
      raw = jsonDecode(raw);
    } catch (_) {
      return [];
    }
  }
  if (raw is! List) return [];
  final seen = <String>{};
  final kinds = [
    for (final v in raw)
      if (v is Map<String, dynamic>) GroupKind.fromJson(v),
  ]..removeWhere((k) => k.id.isEmpty || k.name.isEmpty || !seen.add(k.id));
  if (kinds.isNotEmpty && !seen.contains(kGroupOther)) {
    kinds.add(kOtherGroupKind);
  }
  return kinds;
}

/// The app owner's member id. Pre-added to every group, never removable.
const kYouMemberId = 'member_you';
const kYouMemberName = 'You';

/// Tolerance for money comparisons (a paisa is 0.01; this is half of that).
const kGroupEpsilon = 0.005;

class GroupMember {
  final String id;
  final String name;

  const GroupMember({required this.id, required this.name});

  Map<String, dynamic> toJson() => {'id': id, 'name': name};

  factory GroupMember.fromJson(Map<String, dynamic> json) => GroupMember(
    id: '${json['id'] ?? ''}',
    name: '${json['name'] ?? ''}',
  );

  GroupMember copyWith({String? name}) =>
      GroupMember(id: id, name: name ?? this.name);
}

class GroupShare {
  final String id;
  final String memberId;
  final double amount;

  /// How many shares this member took in a [kSplitShares] expense (2 for a
  /// couple, say). 0 for the other split methods.
  final int weight;

  const GroupShare({
    required this.id,
    required this.memberId,
    required this.amount,
    this.weight = 0,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'memberId': memberId,
    'amount': amount,
    if (weight > 0) 'weight': weight,
  };

  factory GroupShare.fromJson(Map<String, dynamic> json) => GroupShare(
    id: '${json['id'] ?? ''}',
    memberId: '${json['memberId'] ?? ''}',
    amount: (json['amount'] is num) ? (json['amount'] as num).toDouble() : 0.0,
    weight: (json['weight'] is num) ? (json['weight'] as num).toInt() : 0,
  );
}

class GroupExpense {
  final String id;
  final String title;
  final double total;
  final String paidByMemberId;
  final String splitMethod;

  /// When the money was spent (picked by the user; defaults to when added).
  final int createdAt;
  final List<GroupShare> shares;

  /// An expense category id, or '' for none. Only chooses the row's icon:
  /// group money never enters category totals.
  final String categoryId;

  const GroupExpense({
    required this.id,
    required this.title,
    required this.total,
    required this.paidByMemberId,
    required this.splitMethod,
    required this.createdAt,
    this.shares = const [],
    this.categoryId = '',
  });

  GroupExpense copyWith({
    String? title,
    double? total,
    String? paidByMemberId,
    String? splitMethod,
    int? createdAt,
    List<GroupShare>? shares,
    String? categoryId,
  }) => GroupExpense(
    id: id,
    title: title ?? this.title,
    total: total ?? this.total,
    paidByMemberId: paidByMemberId ?? this.paidByMemberId,
    splitMethod: splitMethod ?? this.splitMethod,
    createdAt: createdAt ?? this.createdAt,
    shares: shares ?? this.shares,
    categoryId: categoryId ?? this.categoryId,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'total': total,
    'paidByMemberId': paidByMemberId,
    'splitMethod': splitMethod,
    'createdAt': createdAt,
    'shares': [for (final s in shares) s.toJson()],
    if (categoryId.isNotEmpty) 'categoryId': categoryId,
  };

  factory GroupExpense.fromJson(Map<String, dynamic> json) => GroupExpense(
    id: '${json['id'] ?? ''}',
    title: '${json['title'] ?? ''}',
    total: (json['total'] is num) ? (json['total'] as num).toDouble() : 0.0,
    paidByMemberId: '${json['paidByMemberId'] ?? kYouMemberId}',
    splitMethod: '${json['splitMethod'] ?? kSplitEqual}',
    createdAt: (json['createdAt'] is num)
        ? (json['createdAt'] as num).toInt()
        : 0,
    shares: json['shares'] is List
        ? [
            for (final v in json['shares'] as List)
              if (v is Map<String, dynamic>) GroupShare.fromJson(v),
          ]
        : const [],
    categoryId: '${json['categoryId'] ?? ''}',
  );
}

class GroupSettlement {
  final String id;
  final String fromMemberId;
  final String toMemberId;
  final double amount;
  final int createdAt;

  /// Optional, such as "eSewa" or "cash at lunch".
  final String note;

  const GroupSettlement({
    required this.id,
    required this.fromMemberId,
    required this.toMemberId,
    required this.amount,
    required this.createdAt,
    this.note = '',
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'fromMemberId': fromMemberId,
    'toMemberId': toMemberId,
    'amount': amount,
    'createdAt': createdAt,
    if (note.isNotEmpty) 'note': note,
  };

  factory GroupSettlement.fromJson(Map<String, dynamic> json) => GroupSettlement(
    id: '${json['id'] ?? ''}',
    fromMemberId: '${json['fromMemberId'] ?? ''}',
    toMemberId: '${json['toMemberId'] ?? ''}',
    amount: (json['amount'] is num) ? (json['amount'] as num).toDouble() : 0.0,
    createdAt: (json['createdAt'] is num)
        ? (json['createdAt'] as num).toInt()
        : 0,
    note: '${json['note'] ?? ''}',
  );
}

/// A phone-local bill group. JSON is nested so backups carry one group as one
/// record (members, expenses with shares, and settlements travel with it).
class Group {
  final String id;
  final String name;
  final int createdAt;
  final List<GroupMember> members;
  final List<GroupExpense> expenses;
  final List<GroupSettlement> settlements;

  /// One of [kGroupKinds], or ''.
  final String kind;

  const Group({
    required this.id,
    required this.name,
    required this.createdAt,
    this.members = const [],
    this.expenses = const [],
    this.settlements = const [],
    this.kind = '',
  });

  Group copyWith({
    String? name,
    List<GroupMember>? members,
    List<GroupExpense>? expenses,
    List<GroupSettlement>? settlements,
    String? kind,
  }) => Group(
    id: id,
    name: name ?? this.name,
    createdAt: createdAt,
    members: members ?? this.members,
    expenses: expenses ?? this.expenses,
    settlements: settlements ?? this.settlements,
    kind: kind ?? this.kind,
  );

  String memberName(String id) {
    for (final m in members) {
      if (m.id == id) return m.name;
    }
    return '';
  }

  double get totalExpenses => sumMoney(expenses.map((e) => e.total));

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'createdAt': createdAt,
    'members': [for (final m in members) m.toJson()],
    'expenses': [for (final e in expenses) e.toJson()],
    'settlements': [for (final s in settlements) s.toJson()],
    if (kind.isNotEmpty) 'kind': kind,
  };

  factory Group.fromJson(Map<String, dynamic> json) => Group(
    id: '${json['id'] ?? ''}',
    name: '${json['name'] ?? ''}',
    createdAt: (json['createdAt'] is num)
        ? (json['createdAt'] as num).toInt()
        : 0,
    members: json['members'] is List
        ? [
            for (final v in json['members'] as List)
              if (v is Map<String, dynamic>) GroupMember.fromJson(v),
          ]
        : const [],
    expenses: json['expenses'] is List
        ? [
            for (final v in json['expenses'] as List)
              if (v is Map<String, dynamic>) GroupExpense.fromJson(v),
          ]
        : const [],
    settlements: json['settlements'] is List
        ? [
            for (final v in json['settlements'] as List)
              if (v is Map<String, dynamic>) GroupSettlement.fromJson(v),
          ]
        : const [],
    kind: '${json['kind'] ?? ''}',
  );
}

/// The groups here with what a backup file adds to them: whole groups, and the
/// people, expenses and payments a group here lacks. A record that is in both
/// stays as it is here. [added] counts what came from the file.
({List<Group> groups, int added}) mergeGroups(
  List<Group> here,
  List<Group> file,
) {
  var added = 0;
  List<T> union<T>(List<T> mine, List<T> theirs, String Function(T) id) {
    final seen = {for (final v in mine) id(v)};
    final missing = [
      for (final v in theirs)
        if (id(v).isNotEmpty && seen.add(id(v))) v,
    ];
    added += missing.length;
    return missing.isEmpty ? mine : [...mine, ...missing];
  }

  final out = [...here];
  for (final g in file) {
    if (g.id.isEmpty) continue;
    final at = out.indexWhere((o) => o.id == g.id);
    final mine = at < 0
        ? Group(id: g.id, name: g.name, createdAt: g.createdAt, kind: g.kind)
        : out[at];
    final before = added;
    final merged = mine.copyWith(
      members: union(mine.members, g.members, (m) => m.id),
      expenses: union(mine.expenses, g.expenses, (e) => e.id),
      settlements: union(mine.settlements, g.settlements, (s) => s.id),
    );
    if (at >= 0) {
      out[at] = merged;
    } else {
      // A new group is one change, whatever it holds.
      added = before + 1;
      out.add(merged);
    }
  }
  return (groups: out, added: added);
}

/// The group types after an import. An empty list means the built-in ones.
/// Every type in [used] (by a group) keeps its name and icon.
List<GroupKind> mergeGroupKinds(
  List<GroupKind> here,
  List<GroupKind> file,
  Set<String> used,
) {
  if (here.isEmpty && file.isEmpty) return here;
  final out = [...(here.isEmpty ? file : here)];
  for (final k in [
    ...file,
    for (final k in kDefaultGroupKinds)
      if (used.contains(k.id)) k,
  ]) {
    if (out.any((o) => o.id == k.id)) continue;
    // Other stays last unless it was moved.
    final last = out.isNotEmpty && out.last.id == kGroupOther;
    out.insert(last ? out.length - 1 : out.length, k);
  }
  return out;
}

/// Net balance per member: positive = others owe them, negative = they owe.
Map<String, double> groupBalances(Group group) {
  final net = <String, double>{for (final m in group.members) m.id: 0.0};
  for (final e in group.expenses) {
    for (final s in e.shares) {
      net[s.memberId] = (net[s.memberId] ?? 0.0) - s.amount;
    }
    net[e.paidByMemberId] =
        (net[e.paidByMemberId] ?? 0.0) + e.total;
  }
  for (final s in group.settlements) {
    net[s.fromMemberId] = (net[s.fromMemberId] ?? 0.0) + s.amount;
    net[s.toMemberId] = (net[s.toMemberId] ?? 0.0) - s.amount;
  }
  // Snap to the paisa so "settled" and "owes" compare exactly.
  return {for (final e in net.entries) e.key: roundMoney(e.value)};
}

/// The app owner's balance in one group.
double groupNetForYou(Group group) =>
    groupBalances(group)[kYouMemberId] ?? 0.0;

/// Sums the owner's balance across every group (positive = owed to you).
double groupsOwedToYou(Iterable<Group> groups) {
  var sum = 0.0;
  for (final g in groups) {
    final net = groupNetForYou(g);
    if (net > 0) sum += net;
  }
  return roundMoney(sum);
}

double groupsYouOwe(Iterable<Group> groups) {
  var sum = 0.0;
  for (final g in groups) {
    final net = groupNetForYou(g);
    if (net < 0) sum -= net;
  }
  return roundMoney(sum);
}

/// What one expense means for the owner: positive = you lent that much (you
/// paid and others share it), negative = you borrowed it (someone else paid
/// your share), null = you are not involved.
double? expenseEffectOnYou(GroupExpense e) {
  final paid = e.paidByMemberId == kYouMemberId ? e.total : 0.0;
  var yours = 0.0;
  var inShares = false;
  for (final s in e.shares) {
    if (s.memberId == kYouMemberId) {
      yours += s.amount;
      inShares = true;
    }
  }
  if (paid == 0 && !inShares) return null;
  return roundMoney(paid - yours);
}

/// Has shares or payments in the group, so removing them would break its sums.
bool groupMemberInUse(Group group, String memberId) =>
    group.expenses.any(
      (e) =>
          e.paidByMemberId == memberId ||
          e.shares.any((s) => s.memberId == memberId),
    ) ||
    group.settlements.any(
      (s) => s.fromMemberId == memberId || s.toMemberId == memberId,
    );

/// The group something was last added to, or the newest one: the likeliest
/// place for the next expense. Null when there is none.
Group? latestGroup(Iterable<Group> groups) {
  int last(Group g) => [
    g.createdAt,
    for (final e in g.expenses) e.createdAt,
    for (final s in g.settlements) s.createdAt,
  ].reduce((a, b) => a > b ? a : b);
  Group? best;
  for (final g in groups) {
    if (best == null || last(g) > last(best)) best = g;
  }
  return best;
}

/// Nothing recorded yet: a new group, which is active rather than settled.
bool groupIsNew(Group group) =>
    group.expenses.isEmpty && group.settlements.isEmpty;

bool groupIsSettled(Group group) =>
    !groupIsNew(group) &&
    groupBalances(group).values.every((v) => v.abs() <= kGroupEpsilon);

/// One transfer record: [from] pays [to] [amount].
class GroupTransfer {
  final String from;
  final String to;
  final double amount;

  const GroupTransfer({
    required this.from,
    required this.to,
    required this.amount,
  });
}

/// Who pays whom to settle everyone, in at most one transfer fewer than there
/// are people. Debtors and creditors are matched in member order, never by
/// size: a payment towards one transfer then lowers that transfer alone and
/// leaves everyone else's as it was. Listed largest first.
List<GroupTransfer> simplifyDebts(Map<String, double> balances) {
  final debtors = [
    for (final e in balances.entries)
      if (e.value < -kGroupEpsilon) (id: e.key, amount: -e.value),
  ];
  final creditors = [
    for (final e in balances.entries)
      if (e.value > kGroupEpsilon) (id: e.key, amount: e.value),
  ];
  final out = <GroupTransfer>[];
  var d = 0;
  var c = 0;
  var owed = debtors.isEmpty ? 0.0 : debtors.first.amount;
  var due = creditors.isEmpty ? 0.0 : creditors.first.amount;
  while (d < debtors.length && c < creditors.length) {
    final amount = roundMoney(owed < due ? owed : due);
    out.add(
      GroupTransfer(from: debtors[d].id, to: creditors[c].id, amount: amount),
    );
    owed = roundMoney(owed - amount);
    due = roundMoney(due - amount);
    if (owed <= kGroupEpsilon && ++d < debtors.length) owed = debtors[d].amount;
    if (due <= kGroupEpsilon && ++c < creditors.length) {
      due = creditors[c].amount;
    }
  }
  // Equal amounts keep their order, which List.sort alone does not promise.
  final order = {for (final (i, t) in out.indexed) t: i};
  return out..sort((a, b) {
    final bySize = b.amount.compareTo(a.amount);
    return bySize != 0 ? bySize : order[a]!.compareTo(order[b]!);
  });
}

/// Equal split in paisa units. The remainder goes to the payer first, so
/// shares always add back up to [total]; any sub-paisa residue is absorbed by
/// the payer as well.
Map<String, double> splitEqually(
  double total,
  List<String> memberIds,
  String payerId,
) {
  if (memberIds.isEmpty) return <String, double>{};
  final n = memberIds.length;
  final units = moneyCents(total);
  final base = units ~/ n;
  var remaining = units - base * n;
  final cents = <String, int>{for (final id in memberIds) id: base};
  final order = <String>[
    if (memberIds.contains(payerId)) payerId,
    ...memberIds.where((id) => id != payerId),
  ];
  for (final id in order) {
    if (remaining <= 0) break;
    cents[id] = cents[id]! + 1;
    remaining--;
  }
  return {for (final e in cents.entries) e.key: e.value / 100};
}

/// Split by share counts (2 for a couple, 1 for a single), in paisa units.
/// Members with no share are left out; leftover paisa go to the payer first.
Map<String, double> splitByShares(
  double total,
  Map<String, int> weights,
  String payerId,
) {
  final taking = {
    for (final e in weights.entries)
      if (e.value > 0) e.key: e.value,
  };
  final sum = taking.values.fold<int>(0, (a, b) => a + b);
  if (sum == 0) return <String, double>{};
  final units = moneyCents(total);
  final paisa = {
    for (final e in taking.entries) e.key: units * e.value ~/ sum,
  };
  var remaining = units - paisa.values.fold<int>(0, (a, b) => a + b);
  final order = <String>[
    if (taking.containsKey(payerId)) payerId,
    ...taking.keys.where((id) => id != payerId),
  ];
  for (final id in order) {
    if (remaining <= 0) break;
    paisa[id] = paisa[id]! + 1;
    remaining--;
  }
  return {for (final e in paisa.entries) e.key: e.value / 100};
}

/// Split by typed amounts, in paisa units. Of [memberIds], whoever is not in
/// [typed] shares what is left equally; a typed 0 leaves that person out.
/// Someone who ends up with nothing to pay is not listed.
Map<String, double> splitByAmounts(
  double total,
  Map<String, double> typed,
  List<String> memberIds,
  String payerId,
) {
  final blank = [
    for (final id in memberIds)
      if (!typed.containsKey(id)) id,
  ];
  final left = roundMoney(total - sumMoney(typed.values));
  final rest = left > 0
      ? splitEqually(left, blank, payerId)
      : const <String, double>{};
  return {
    for (final id in memberIds)
      if ((typed[id] ?? rest[id] ?? 0) > 0) id: typed[id] ?? rest[id]!,
  };
}

/// Split by percentages, in paisa units. Each share is rounded down to the
/// paisa and the leftover paisa go one each to the largest remainders (ties:
/// the payer first, then the order given), so when the percentages add up to
/// 100 the shares add up to [total] exactly.
Map<String, double> splitByPercent(
  double total,
  Map<String, double> percents,
  String payerId,
) {
  final taking = {
    for (final e in percents.entries)
      if (e.value > 0) e.key: e.value,
  };
  if (taking.isEmpty) return <String, double>{};
  final units = moneyCents(total);
  final exact = {for (final e in taking.entries) e.key: units * e.value / 100};
  final paisa = {for (final e in exact.entries) e.key: (e.value + 1e-9).floor()};
  final percentSum = taking.values.fold<double>(0, (a, b) => a + b);
  if ((percentSum - 100).abs() < 0.005) {
    var remaining = units - paisa.values.fold<int>(0, (a, b) => a + b);
    final order = <String>[
      if (taking.containsKey(payerId)) payerId,
      ...taking.keys.where((id) => id != payerId),
    ]..sort((a, b) {
        final ra = exact[a]! - paisa[a]!;
        final rb = exact[b]! - paisa[b]!;
        return rb.compareTo(ra);
      });
    for (final id in order) {
      if (remaining <= 0) break;
      paisa[id] = paisa[id]! + 1;
      remaining--;
    }
  } else {
    for (final e in exact.entries) {
      paisa[e.key] = e.value.round();
    }
  }
  return {for (final e in paisa.entries) e.key: e.value / 100};
}

/// What one member paid out for the group's expenses.
double paidByMember(Group group, String memberId) => group.expenses
    .where((e) => e.paidByMemberId == memberId)
    .map((e) => e.total)
    .fold<double>(0.0, (sum, v) => roundMoney(sum + v));

/// What the group's expenses cost one member.
double shareOfMember(Group group, String memberId) {
  var sum = 0.0;
  for (final e in group.expenses) {
    for (final s in e.shares) {
      if (s.memberId == memberId) sum += s.amount;
    }
  }
  return roundMoney(sum);
}

/// The plain-text summary people send to friends who don't have the app.
/// [youName] replaces "You", which would point at the reader once sent.
String groupSummaryText(
  Group group, {
  required String youName,
  required String Function(double) format,
  required String Function(DateTime) date,
}) {
  String name(String id) =>
      id == kYouMemberId ? youName : group.memberName(id);
  final out = StringBuffer('${group.name}: group expenses')
    ..write('\nTotal spent: ${format(group.totalExpenses)}');
  final transfers = simplifyDebts(groupBalances(group));
  if (transfers.isEmpty) {
    out.write('\n\nAll settled up.');
  } else {
    out.write('\n\nTo settle up:');
    for (final t in transfers) {
      out.write('\n- ${name(t.from)} pays ${name(t.to)}: ${format(t.amount)}');
    }
  }
  if (group.expenses.isNotEmpty) {
    final newest = [...group.expenses]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    out.write('\n\nExpenses:');
    for (final e in newest) {
      final day = date(DateTime.fromMillisecondsSinceEpoch(e.createdAt));
      out.write(
        '\n- $day, ${e.title.isEmpty ? 'Expense' : e.title}: '
        '${format(e.total)}, paid by ${name(e.paidByMemberId)}',
      );
    }
  }
  out.write('\n\nShared from Dhadda.');
  return out.toString();
}

/// Decodes the nested group JSON used by backups and the prefs backend.
List<Group> decodeGroups(Object? raw) {
  if (raw is! List) return <Group>[];
  return raw
      .whereType<Map<String, dynamic>>()
      .map(Group.fromJson)
      .toList();
}

String encodeGroups(Iterable<Group> groups) =>
    jsonEncode([for (final g in groups) g.toJson()]);

// The split rules of a group expense: blanks share the rest, every share adds
// back to the bill to the paisa, and an edited expense keeps its own split.
import 'package:expense/group_split.dart';
import 'package:expense/groups.dart';
import 'package:expense/money_math.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const you = kYouMemberId;
  const members = [
    GroupMember(id: you, name: 'You'),
    GroupMember(id: 'a', name: 'Ana'),
    GroupMember(id: 'b', name: 'Bikash'),
    GroupMember(id: 'c', name: 'Chet'),
  ];
  String money(double v) => 'Rs ${moneyText(v)}';

  Map<String, double> shares(GroupSplit s, double total) =>
      s.shares(total, members, you);

  group('amounts', () {
    test('people left blank share the rest equally', () {
      const s = GroupSplit(method: kSplitExact, amounts: {'a': 1500});
      expect(shares(s, 3600), {you: 700, 'a': 1500, 'b': 700, 'c': 700});
      expect(s.problem(3600, members, money), isNull);
      expect(s.summary(3600, members, money), 'Rs 2100 left, Rs 700 each');
    });

    test('nothing typed is an equal split', () {
      const s = GroupSplit(method: kSplitExact);
      expect(shares(s, 100), {you: 25, 'a': 25, 'b': 25, 'c': 25});
      expect(s.summary(100, members, money), 'Rs 25 each · 4 people');
    });

    test('a typed 0 leaves that person out', () {
      const s = GroupSplit(method: kSplitExact, amounts: {'a': 0});
      expect(shares(s, 90), {you: 30, 'b': 30, 'c': 30});
      expect(s.label(90, members, you), 'By amount · 3 people');
    });

    test('leftover paisa are never lost', () {
      for (final total in [0.01, 0.05, 100.0, 999.99, 1000.01]) {
        const s = GroupSplit(method: kSplitExact, amounts: {'a': 0});
        expect(sumMoney(shares(s, total).values), total);
      }
    });

    test('too much, or not enough with nobody blank, cannot be saved', () {
      const over = GroupSplit(method: kSplitExact, amounts: {'a': 120});
      expect(over.problem(100, members, money), 'Rs 20 more than the bill');
      const short = GroupSplit(
        method: kSplitExact,
        amounts: {you: 10, 'a': 10, 'b': 10, 'c': 10},
      );
      expect(short.problem(100, members, money), 'Rs 60 still to assign');
      expect(short.problem(40, members, money), isNull);
      expect(short.problem(null, members, money), isNotNull);
    });
  });

  group('percent', () {
    test('people left blank share the rest equally', () {
      const s = GroupSplit(method: kSplitPercent, percents: {'a': 40});
      expect(shares(s, 1000), {you: 200, 'a': 400, 'b': 200, 'c': 200});
      expect(s.summary(1000, members, money), '60% left, 20% each');
    });

    test('blank thirds still add up', () {
      const s = GroupSplit(method: kSplitPercent, percents: {'a': 0});
      for (final total in [100.0, 0.05, 999.99]) {
        expect(sumMoney(shares(s, total).values), total);
      }
    });

    test('over or under 100 cannot be saved', () {
      const over = GroupSplit(
        method: kSplitPercent,
        percents: {you: 60, 'a': 52.5},
      );
      expect(over.problem(100, members, money), '12.5% more than 100%');
      const short = GroupSplit(
        method: kSplitPercent,
        percents: {you: 10, 'a': 10, 'b': 10, 'c': 10},
      );
      expect(short.problem(100, members, money), '60% still to assign');
    });
  });

  test('an equal split and a split by shares need somebody', () {
    const nobody = GroupSplit(leftOut: {you, 'a', 'b', 'c'});
    expect(nobody.problem(100, members, money), isNotNull);
    const none = GroupSplit(
      method: kSplitShares,
      weights: {you: 0, 'a': 0, 'b': 0, 'c': 0},
    );
    expect(none.problem(100, members, money), isNotNull);
    const couple = GroupSplit(
      method: kSplitShares,
      weights: {'a': 2, 'b': 0, 'c': 0},
    );
    expect(shares(couple, 900), {you: 300, 'a': 600});
  });

  test('editing reads back the same shares for every method', () {
    const splits = [
      GroupSplit(leftOut: {'c'}),
      GroupSplit(method: kSplitExact, amounts: {'a': 33.33, 'c': 0}),
      GroupSplit(method: kSplitPercent, percents: {'a': 33.3, 'c': 0}),
      GroupSplit(method: kSplitShares, weights: {'a': 2, 'c': 0}),
    ];
    for (final s in splits) {
      for (final total in [100.0, 777.77, 3600.0]) {
        final before = shares(s, total);
        final saved = GroupExpense(
          id: 'e',
          title: '',
          total: total,
          paidByMemberId: you,
          splitMethod: s.method,
          createdAt: 0,
          shares: [
            for (final e in before.entries)
              GroupShare(
                id: '',
                memberId: e.key,
                amount: e.value,
                weight: s.method == kSplitShares ? s.weightOf(e.key) : 0,
              ),
          ],
        );
        final again = GroupSplit.of(saved, members);
        expect(shares(again, total), before, reason: '${s.method} $total');
        expect(again.problem(total, members, money), isNull);
        // Chet was not part of it, and a bigger bill does not add him.
        expect(shares(again, total).containsKey('c'), isFalse);
      }
    }
  });

  test('the newest activity picks the group for a new expense', () {
    const old = Group(
      id: 'old',
      name: 'Old',
      createdAt: 1,
      expenses: [
        GroupExpense(
          id: 'e',
          title: '',
          total: 1,
          paidByMemberId: you,
          splitMethod: kSplitEqual,
          createdAt: 9,
        ),
      ],
    );
    const fresh = Group(id: 'new', name: 'New', createdAt: 5);
    expect(latestGroup([fresh, old])!.id, 'old');
    expect(latestGroup(const []), isNull);
  });
}

String moneyText(double v) =>
    v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(2);

// What a group's picture and PDF say: who pays whom, how each balance came
// about, and every expense and payment behind it.
import 'package:flutter/painting.dart' show Color;

import '../app_dates.dart';
import '../format.dart';
import 'report_page.dart';

const _balances = ReportColumns(
  ['Name', 'Paid', 'Share', 'Balance'],
  [30, 22, 22, 22],
  figures: 3,
);
const _balancesPaidBack = ReportColumns(
  ['Name', 'Paid', 'Share', 'Paid back', 'Balance'],
  [26, 20, 20, 20, 20],
  figures: 4,
);
const _expenses = ReportColumns(
  ['Date', 'Expense', 'Paid by', 'Split between', 'Amount'],
  [14, 32, 18, 26, 20],
);
const _payments = ReportColumns(
  ['Date', 'Payment', 'Note', 'Amount'],
  [14, 50, 26, 20],
);

Report groupReport(
  Group group, {
  required String youName,
  required bool a4,
  required Color received,
  required Color owed,
  DateTime? now,
}) {
  String name(String id) => id == kYouMemberId ? youName : group.memberName(id);
  DateTime day(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);

  final expenses = oldestFirst(group.expenses, (e) => e.createdAt);
  final payments = oldestFirst(group.settlements, (p) => p.createdAt);
  final net = groupBalances(group);
  final transfers = simplifyDebts(net);
  final dates = [
    for (final e in expenses) e.createdAt,
    for (final p in payments) p.createdAt,
  ]..sort();

  final paid = <String, double>{};
  final share = <String, double>{};
  // What someone paid back, less what they were paid back.
  final back = <String, double>{};
  void add(Map<String, double> to, String id, double v) =>
      to[id] = (to[id] ?? 0) + v;
  for (final e in expenses) {
    add(paid, e.paidByMemberId, e.total);
    for (final s in e.shares) {
      add(share, s.memberId, s.amount);
    }
  }
  for (final p in payments) {
    add(back, p.fromMemberId, p.amount);
    add(back, p.toMemberId, -p.amount);
  }
  double of(Map<String, double> m, String id) => roundMoney(m[id] ?? 0);

  String signed(double v) => v.abs() <= kGroupEpsilon
      ? '–'
      : v > 0
      ? '+${money(v)}'
      : '−${money(-v)}';
  Color? tone(double v) => v.abs() <= kGroupEpsilon
      ? null
      : v > 0
      ? received
      : owed;

  final everyone = {for (final m in group.members) m.id};
  String split(GroupExpense e) {
    final ids = {
      for (final s in e.shares)
        if (s.amount > 0) s.memberId,
    };
    return ids.length == everyone.length && ids.containsAll(everyone)
        ? 'Everyone'
        : ids.map(name).join(', ');
  }

  final balances = payments.isEmpty ? _balances : _balancesPaidBack;
  final names = [for (final m in group.members) name(m.id)];
  String title(GroupExpense e) => e.title.isEmpty ? 'Expense' : e.title;

  return Report(
    fileName: 'dhadda-${reportFileName(group.name, 'group')}',
    made: now ?? DateTime.now(),
    head: ReportHead(
      title: group.name,
      lines: [
        names.length < 2
            ? names.join()
            : '${names.take(names.length - 1).join(', ')} and ${names.last}',
        if (dates.isNotEmpty) reportDates(day(dates.first), day(dates.last)),
      ],
      label: 'Total spent',
      amount: money(group.totalExpenses),
    ),
    sections: [
      if (!groupIsNew(group))
        ReportSection('To settle up', [
          if (transfers.isEmpty) const ReportNote('All settled up.'),
          for (final t in transfers)
            ReportRow('${name(t.from)} pays ${name(t.to)}', money(t.amount)),
        ]),
      if (!groupIsNew(group))
        ReportSection('Balances', columns: a4 ? balances.head : null, [
          for (final m in group.members)
            if (a4)
              balances.row([
                name(m.id),
                money(of(paid, m.id)),
                money(of(share, m.id)),
                if (payments.isNotEmpty) signed(of(back, m.id)),
                signed(net[m.id] ?? 0),
              ], tone: tone(net[m.id] ?? 0))
            else
              ReportRow(
                name(m.id),
                (net[m.id] ?? 0).abs() <= kGroupEpsilon
                    ? 'Settled'
                    : money(net[m.id]!.abs()),
                subtitle: [
                  'Paid ${money(of(paid, m.id))} · '
                      'Share ${money(of(share, m.id))}',
                  if (of(back, m.id) > 0) 'Paid back ${money(of(back, m.id))}',
                  if (of(back, m.id) < 0) 'Received ${money(-of(back, m.id))}',
                ].join('\n'),
                caption: (net[m.id] ?? 0).abs() <= kGroupEpsilon
                    ? null
                    : net[m.id]! > 0
                    ? 'gets back'
                    : 'owes',
                tone: tone(net[m.id] ?? 0),
              ),
        ]),
      ReportSection(
        'Expenses',
        expenses.isEmpty
            ? const [ReportNote('No expenses yet.')]
            : a4
            ? [
                for (final e in expenses)
                  _expenses.row([
                    appDayShort(day(e.createdAt)),
                    title(e),
                    name(e.paidByMemberId),
                    split(e),
                    money(e.total),
                  ], main: 1),
              ]
            : pictureRows([
                for (final e in expenses)
                  ReportRow(
                    title(e),
                    money(e.total),
                    subtitle: [
                      appDayShort(day(e.createdAt)),
                      '${name(e.paidByMemberId)} paid',
                      if (split(e) != 'Everyone') 'for ${split(e)}',
                    ].join(' · '),
                  ),
              ]),
        columns: a4 && expenses.isNotEmpty ? _expenses.head : null,
      ),
      if (payments.isNotEmpty)
        ReportSection(
          'Payments',
          a4
              ? [
                  for (final p in payments)
                    _payments.row([
                      appDayShort(day(p.createdAt)),
                      '${name(p.fromMemberId)} paid ${name(p.toMemberId)}',
                      p.note,
                      money(p.amount),
                    ], main: 1),
                ]
              : pictureRows([
                  for (final p in payments)
                    ReportRow(
                      '${name(p.fromMemberId)} paid ${name(p.toMemberId)}',
                      money(p.amount),
                      subtitle: [
                        appDayShort(day(p.createdAt)),
                        if (p.note.trim().isNotEmpty) p.note.trim(),
                      ].join(' · '),
                    ),
                ]),
          columns: a4 ? _payments.head : null,
        ),
    ],
  );
}

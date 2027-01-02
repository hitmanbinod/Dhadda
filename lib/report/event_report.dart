// What an event's picture and PDF say.
import 'package:flutter/painting.dart' show Color;

import '../app_dates.dart';
import '../format.dart';
import '../store.dart';
import 'report_page.dart';

const _columns = ReportColumns(
  ['Date', 'Entry', 'Category', 'Payment', 'Amount'],
  [14, 34, 24, 16, 20],
);

Report eventReport(
  ExpenseStore store,
  Project event, {
  required bool a4,
  required Color received,
  DateTime? now,
}) {
  // Oldest first: an event reads from its first day.
  final txns = oldestFirst(store.projectTxns(event.id), (t) => t.date);
  final byCategory = <String, double>{};
  for (final t in txns) {
    if (!t.isExpense) continue;
    byCategory[t.categoryId] = (byCategory[t.categoryId] ?? 0) + t.amount;
  }
  final spent = sumMoney(byCategory.values);
  final income = sumMoney([
    for (final t in txns)
      if (!t.isExpense) t.amount,
  ]);
  final days = txns.isEmpty
      ? 0
      : DateTime.utc(
                  txns.last.dateTime.year,
                  txns.last.dateTime.month,
                  txns.last.dateTime.day,
                )
                .difference(
                  DateTime.utc(
                    txns.first.dateTime.year,
                    txns.first.dateTime.month,
                    txns.first.dateTime.day,
                  ),
                )
                .inDays +
            1;

  String name(Txn t) =>
      t.note.trim().isEmpty ? store.categoryOf(t.categoryId).name : t.note;
  String amount(Txn t) => t.isExpense ? money(t.amount) : '+${money(t.amount)}';

  return Report(
    fileName: 'dhadda-${reportFileName(event.name, 'event')}',
    made: now ?? DateTime.now(),
    head: ReportHead(
      title: event.name,
      lines: [
        if (txns.isNotEmpty)
          reportDates(txns.first.dateTime, txns.last.dateTime),
        if (event.note.trim().isNotEmpty) event.note.trim(),
      ],
      label: 'Spent',
      amount: money(spent),
      facts: [
        if (income > 0) ('Income', money(income)),
        if (days > 1) ('Per day', money(roundMoney(spent / days))),
        ('Entries', '${txns.length}'),
      ],
    ),
    sections: [
      if (byCategory.isNotEmpty)
        ReportSection(
          'By category',
          categoryRows(byCategory, store.categoryOf),
        ),
      ReportSection(
        'Entries',
        txns.isEmpty
            ? const [ReportNote('No entries yet.')]
            : a4
            ? [
                for (final t in txns)
                  _columns.row(
                    [
                      appDayShort(t.dateTime),
                      name(t),
                      store.categoryOf(t.categoryId).name,
                      paymentModeLabel(t.mode),
                      amount(t),
                    ],
                    main: 1,
                    tone: t.isExpense ? null : received,
                  ),
              ]
            : pictureRows([
                for (final t in txns)
                  ReportRow(
                    name(t),
                    amount(t),
                    subtitle:
                        '${appDayShort(t.dateTime)} · '
                        '${store.categoryOf(t.categoryId).name}',
                    tone: t.isExpense ? null : received,
                  ),
              ]),
        columns: a4 && txns.isNotEmpty ? _columns.head : null,
      ),
    ],
  );
}

String _money(ExpenseStore store, double v) {
  return '${store.currency} ${moneyNumber(v)}';
}

/// The event as plain text, for a chat. The currency is its code, which every
/// app can show.
String eventSummaryText(ExpenseStore store, Project p) {
  final txns = store.projectTxns(p.id).toList()
    ..sort((a, b) => b.date.compareTo(a.date));
  final spent = txns.fold(0.0, (s, t) => t.isExpense ? s + t.amount : s);
  final income = txns.fold(0.0, (s, t) => t.isExpense ? s : s + t.amount);
  final b = StringBuffer('${p.name} - event report');
  if (p.note.isNotEmpty) b.write('\n${p.note}');
  if (txns.isNotEmpty) {
    b.write('\n${reportDates(txns.last.dateTime, txns.first.dateTime)}');
  }
  b.write(
    '\nSpent ${_money(store, spent)} - Income ${_money(store, income)}'
    ' - ${txns.length} entries',
  );
  final cats = _byCategory(store, txns);
  if (cats.isNotEmpty) {
    b.write('\n\nBy category:');
    for (final e in cats.take(10)) {
      b.write('\n- ${e.key}: ${_money(store, e.value)}');
    }
  }
  if (txns.isNotEmpty) {
    b.write('\n\nEntries:');
    for (final t in txns.take(15)) {
      b.write(
        '\n- ${dayStr(t.dateTime)} - ${t.note.isEmpty ? store.categoryOf(t.categoryId).name : t.note}'
        ' - ${t.isExpense ? '-' : '+'}${_money(store, t.amount)}',
      );
    }
    if (txns.length > 15) b.write('\n- and ${txns.length - 15} more');
  }
  b.write('\n\nShared from Dhadda.');
  return b.toString();
}

List<MapEntry<String, double>> _byCategory(ExpenseStore store, List<Txn> txns) {
  final m = <String, double>{};
  for (final t in txns) {
    if (!t.isExpense) continue;
    final name = store.categoryOf(t.categoryId).name;
    m[name] = (m[name] ?? 0) + t.amount;
  }
  final entries = m.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return entries;
}

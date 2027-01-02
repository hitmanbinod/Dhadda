// What the Insights picture and PDF say: the figures of the page for the
// period and filters it shows, section by section.
import 'package:flutter/material.dart';

import '../app_dates.dart';
import '../format.dart';
import '../insight_data.dart';
import '../insight_layout.dart';
import '../theme/palette.dart';
import '../widgets/parts_bar.dart';
import 'report_page.dart';

/// Everything the report needs that [InsightData] does not hold.
class InsightReportInfo {
  const InsightReportInfo({
    required this.data,
    required this.hidden,
    required this.accountLabel,
    required this.toReceive,
    required this.toReturn,
    required this.generatedAt,
    this.ledgerNames = const {},
    this.eventNames = const {},
    this.loanAgeingLine,
  });

  final InsightData data;

  /// Amounts are hidden in the app, so they are here.
  final bool hidden;
  final String accountLabel;
  final double toReceive;
  final double toReturn;
  final DateTime generatedAt;
  final Map<String, String> ledgerNames;
  final Map<String, String> eventNames;
  final String? loanAgeingLine;

  String amount(double v) => moneyOrHidden(v, hidden);

  DateTime get _last =>
      DateTime(data.end.year, data.end.month, data.end.day - 1);

  /// The period by its own name: "This month" means nothing a month later.
  String get title {
    switch (data.filters.date) {
      case 'month' || 'lastMonth':
        return appMonthStr(data.start);
      case 'last3' || 'last6' || 'year':
        final from = appMonthStr(data.start), to = appMonthStr(_last);
        if (from == to) return to;
        return from.split(' ').last == to.split(' ').last
            ? '${appMonthName(data.start)} – $to'
            : '$from – $to';
      default:
        return data.periodLabel;
    }
  }

  List<String> get lines {
    final f = data.filters;
    final unfinished = generatedAt.isBefore(_last) && data.elapsedDays > 0;
    return [
      [
        accountLabel,
        if (f.type != 'all') f.typeLabel,
        if (f.category != 'all') _category(f.category).name,
        if (f.payment != 'all') paymentModeLabel(f.payment),
      ].join(' · '),
      if (unfinished && f.date != 'all') 'Up to ${appDayShort(generatedAt)}',
    ];
  }

  /// The period compared with, by name where it is one month.
  String get compareName {
    final start = data.compareStart;
    final month =
        data.filters.date == 'month' || data.filters.date == 'lastMonth';
    if (!month || start == null) return data.compareLabel;
    return data.filters.compare == InsightCompare.yearAgo
        ? appMonthStr(start)
        : appMonthName(start);
  }

  String? get compareLine {
    final change = data.spendChange;
    if (change == null) return null;
    final pct = (change * 100).round();
    return pct == 0
        ? 'Same as $compareName'
        : '${percentText(pct.abs())} ${pct < 0 ? 'less' : 'more'} '
              'than $compareName';
  }

  Category _category(String id) =>
      data.categories.where((c) => c.id == id).firstOrNull ??
      Category(id: id, name: 'Other', icon: 0xe148, color: 0xFF607D8B);
}

Report insightReport(
  InsightReportInfo info,
  List<InsightCard> cards, {
  required AppColors colors,
}) {
  final d = info.data;
  return Report(
    fileName: 'dhadda-insights-${reportFileName(info.title, 'report')}',
    made: info.generatedAt,
    head: ReportHead(
      title: info.title,
      lines: info.lines,
      label: 'Spent',
      amount: info.amount(d.spend),
      change: info.compareLine,
      facts: [
        ('Income', d.income > 0 ? info.amount(d.income) : '–'),
        ('Net', info.amount(d.net)),
        ('Per day', info.amount(d.perDay)),
      ],
    ),
    sections: [
      // What was spent opens the report; the rest follows the page.
      for (final card in [
        ...cards.where((c) => c == InsightCard.whereItWent),
        ...cards.where((c) => c != InsightCard.whereItWent),
      ])
        if (_section(card, info, colors) case final section?)
          if (section.rows.isNotEmpty) section,
    ],
  );
}

/// The biggest five of [totals].
List<Widget> _top(
  InsightReportInfo info,
  Map<String, double> totals, [
  Map<String, String> names = const {},
]) {
  final entries = totals.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return [
    for (final e in entries.take(5))
      ReportRow(names[e.key] ?? e.key, info.amount(e.value)),
  ];
}

ReportSection? _section(
  InsightCard card,
  InsightReportInfo info,
  AppColors colors,
) {
  final d = info.data;
  ReportSection section(List<Widget> rows, {String? note}) =>
      ReportSection(card.title, rows, note: note);
  switch (card) {
    case InsightCard.summary || InsightCard.calendar:
      return null;
    case InsightCard.whereItWent:
      return d.byCategory.isEmpty
          ? null
          : section(
              categoryRows(d.byCategory, info._category, hidden: info.hidden),
            );
    case InsightCard.cashFlow:
      final bars = cashFlowBars(d, info.generatedAt);
      return section(bars.isEmpty ? const [] : [ReportBars(bars)]);
    case InsightCard.trend:
      final compared =
          d.filters.compare != InsightCompare.off && d.previousSpend > 0;
      final projected = d.filters.date == 'month' ? d.projected : null;
      return section([
        ReportTrend(
          // Days to come are not days without spending.
          now: d.trend.take(d.elapsedDays).toList(),
          before: compared ? d.previousTrend : const [],
          days: d.totalDays,
          nowName: info.title,
          beforeName:
              '${info.compareName[0].toUpperCase()}'
              '${info.compareName.substring(1)}',
          from: appDayShort(d.start),
          to: appDayShort(info._last),
        ),
        if (projected != null)
          ReportNote('On pace for ${info.amount(projected)} by month end'),
      ]);
    case InsightCard.movers:
      return section(note: 'vs ${info.compareName}', [
        for (final m in d.movers)
          ReportRow(
            m.name,
            '${m.change! < 0 ? '↓' : '↑'} '
            '${percentText((m.change!.abs() * 100).round())}',
          ),
      ]);
    case InsightCard.rhythm:
      return section(
        note: 'Average net ${info.amount(d.averageSavedPerMonth)}',
        [
          ReportBars([
            for (final b in d.rhythmBuckets)
              (appTrendMonthShort(b.start), b.spend, b.income),
          ]),
        ],
      );
    case InsightCard.loans:
      return section(
        info.toReceive == 0 && info.toReturn == 0
            ? const [ReportNote('All settled. Nothing to receive or pay back.')]
            : [
                ReportRow('To receive', info.amount(info.toReceive)),
                ReportRow('To pay back', info.amount(info.toReturn)),
              ],
      );
    case InsightCard.largest:
      return section([
        for (final t in d.topExpenses.take(5))
          ReportRow(
            t.note.trim().isEmpty ? info._category(t.categoryId).name : t.note,
            info.amount(t.amount),
            subtitle:
                '${appDayShort(t.dateTime)} · '
                '${info._category(t.categoryId).name}',
          ),
      ]);
    case InsightCard.howYouPay:
      final entries = d.byPayment.entries.where((e) => e.value > 0).toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      return section([
        ReportParts([
          for (final (i, e) in entries.indexed)
            (e.value, PartsBar.shade(colors, i)),
        ]),
        for (final (i, e) in entries.indexed)
          ReportRow(
            paymentModeLabel(e.key),
            info.amount(e.value),
            dot: PartsBar.shade(colors, i),
            share: sharePercent(e.value, d.spend),
          ),
      ]);
    case InsightCard.topNotes:
      return section(
        _top(info, {
          // Notes are added up in lower case.
          for (final e in d.byNote.entries)
            '${e.key[0].toUpperCase()}${e.key.substring(1)}': e.value,
        }),
      );
    case InsightCard.topMerchants:
      return section(_top(info, d.byMerchant));
    case InsightCard.incomeSources:
      return section(_top(info, d.byIncomeSource));
    case InsightCard.personalBusiness:
      return section(_top(info, d.byLedger, info.ledgerNames));
    case InsightCard.events:
      return section(_top(info, d.byEvent, info.eventNames));
    case InsightCard.weekday:
      const days = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
      return section([
        ReportBars(income: false, [
          for (var i = 0; i < 7; i++) (days[i], d.byWeekday[i], 0),
        ]),
      ]);
    case InsightCard.noSpend:
      final free = d.totalDays - d.spendDays;
      return section([
        ReportRow('Days without spending', '$free'),
        ReportRow('Longest run', _days(d.longestNoSpendStreak)),
      ]);
    case InsightCard.recurring:
      return section([
        for (final r in d.recurring)
          ReportRow(
            r.name,
            info.amount(r.perMonth),
            subtitle: '${r.months} of ${r.window} months',
            caption: 'a month',
          ),
      ]);
    case InsightCard.biggestDay:
      final big = d.biggestDay;
      return section([
        if (big != null) ReportRow(dayStr(big.day), info.amount(big.amount)),
      ]);
    case InsightCard.loanAgeing:
      final line = info.loanAgeingLine;
      return section([if (line != null) ReportNote(line)]);
  }
}

String _days(int n) => n == 1 ? '1 day' : '$n days';

/// Cash flow as labelled bars: weeks by their days ("7–13"), a week without
/// money in its place, and nothing for weeks to come; else months, the last
/// twelve at most.
List<(String, double, double)> cashFlowBars(InsightData d, DateTime now) {
  final buckets = d.buckets;
  if (buckets.isEmpty) return const [];
  if (!d.weeklyBuckets) {
    final shown = buckets.length > 12
        ? buckets.sublist(buckets.length - 12)
        : buckets;
    return [
      for (final b in shown) (appTrendMonthShort(b.start), b.spend, b.income),
    ];
  }
  final byStart = {for (final b in buckets) dayKey(b.start): b};
  final last = DateTime(d.end.year, d.end.month, d.end.day - 1);
  final bars = <(String, double, double)>[];
  var week = DateTime(
    d.start.year,
    d.start.month,
    d.start.day - (d.start.weekday - 1),
  );
  while (!week.isAfter(last)) {
    final from = week.isBefore(d.start) ? d.start : week;
    final end = DateTime(week.year, week.month, week.day + 6);
    final to = end.isAfter(last) ? last : end;
    final bucket = byStart[dayKey(week)];
    if (bucket != null || !from.isAfter(now)) {
      final a = appDayOfMonth(from), b = appDayOfMonth(to);
      bars.add((
        a == b ? '$a' : '$a–$b',
        bucket?.spend ?? 0,
        bucket?.income ?? 0,
      ));
    }
    week = DateTime(week.year, week.month, week.day + 7);
  }
  return bars;
}

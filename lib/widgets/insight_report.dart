import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_dates.dart';
import '../format.dart';
import '../insight_data.dart';
import '../insight_layout.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';

/// The report is always light ("porcelain") regardless of the live app theme.
/// It uses the app's own type scale, so Devanagari amounts render identically
/// to the rest of Dhadda.
abstract final class ReportLayout {
  static const double width = 1080;
  static const double pageHeight = 1528; // A4 aspect at 1080 wide
  static const double pad = 56;
  static const double header = 196;
  static const double footer = 92;
  static const double gap = 24;

  static double height(InsightCard card) => switch (card) {
    InsightCard.highlights => 184,
    InsightCard.summary => 296,
    InsightCard.cashFlow => 320,
    InsightCard.whereItWent => 380,
    InsightCard.trend => 320,
    InsightCard.forecast => 208,
    InsightCard.movers => 252,
    InsightCard.howYouPay => 300,
    InsightCard.rhythm => 360,
    InsightCard.loans => 196,
    InsightCard.largest => 412,
    InsightCard.topNotes => 260,
    InsightCard.weekday => 232,
    InsightCard.incomeSources => 300,
    InsightCard.personalBusiness => 240,
    InsightCard.noSpend => 196,
    InsightCard.recurring => 300,
    InsightCard.biggestDay => 196,
    InsightCard.loanAgeing => 266,
    InsightCard.events => 300,
  };

  /// Greedy packing: header + summary always occupy page 1.
  static List<List<InsightCard>> paginate(List<InsightCard> selected) {
    const usable = pageHeight - header - footer - 2 * pad;
    final pages = <List<InsightCard>>[];
    final summary = selected.contains(InsightCard.summary);
    final rest =
        selected.where((c) => c != InsightCard.summary).toList(growable: false);
    var current = <InsightCard>[];
    var used = 0.0;
    if (summary) {
      current.add(InsightCard.summary);
      used = height(InsightCard.summary) + gap;
    }
    for (final card in rest) {
      final h = height(card) + gap;
      if (current.isNotEmpty && used + h > usable) {
        pages.add(current);
        current = <InsightCard>[];
        used = 0;
      }
      current.add(card);
      used += h;
    }
    if (current.isNotEmpty) pages.add(current);
    if (pages.isEmpty) pages.add(<InsightCard>[InsightCard.summary]);
    return pages;
  }
}

/// Immutable inputs to a rendered report page.
@immutable
class InsightReportInfo {
  const InsightReportInfo({
    required this.data,
    required this.hidden,
    required this.accountLabel,
    required this.toReceive,
    required this.toReturn,
    required this.accent,
    required this.generatedAt,
  });

  final InsightData data;
  final bool hidden;
  final String accountLabel;
  final double toReceive;
  final double toReturn;
  final Color accent;
  final DateTime generatedAt;

  String amount(double v) => hidden ? hiddenMoney() : money(v);

  String get filterLine =>
      '${data.periodLabel}  ·  $accountLabel  ·  ${data.filters.typeLabel}'
      '${data.filters.category == 'all' ? '' : '  ·  Category'}'
      '${data.filters.payment == 'all' ? '' : '  ·  Payment'}';

  String get compareLine => data.filters.compare == InsightCompare.off
      ? 'Comparison off'
      : data.spendChange == null
      ? 'No previous data to compare'
      : '${(data.spendChange! * 100).abs().round()}% '
          '${data.spendChange! < 0 ? 'less' : 'more'} than ${data.compareLabel}';
}

/// One tall report for image export.
class InsightReportDocument extends StatelessWidget {
  const InsightReportDocument({
    super.key,
    required this.info,
    required this.sections,
  });

  final InsightReportInfo info;
  final List<InsightCard> sections;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: ReportLayout.width,
      child: DecoratedBox(
        decoration: const BoxDecoration(color: DesignTokens.lightBg),
        child: Padding(
          padding: const EdgeInsets.all(ReportLayout.pad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              _ReportHeader(info: info),
              const SizedBox(height: ReportLayout.gap),
              _ReportSummary(info: info),
              for (final card in sections) ...[
                const SizedBox(height: ReportLayout.gap),
                SizedBox(
                  height: ReportLayout.height(card),
                  child: ClipRect(
                    child: _ReportCard(card: card, info: info),
                  ),
                ),
              ],
              const SizedBox(height: ReportLayout.gap),
              _ReportFooter(info: info, page: 1, pages: 1),
            ],
          ),
        ),
      ),
    );
  }
}

/// A single A4 page, rendered to its own image for the PDF.
class InsightReportPage extends StatelessWidget {
  const InsightReportPage({
    super.key,
    required this.info,
    required this.cards,
    required this.page,
    required this.pages,
  });

  final InsightReportInfo info;
  final List<InsightCard> cards;
  final int page;
  final int pages;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: ReportLayout.width,
      height: ReportLayout.pageHeight,
      child: DecoratedBox(
        decoration: const BoxDecoration(color: DesignTokens.lightBg),
        child: Padding(
          padding: const EdgeInsets.all(ReportLayout.pad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ReportHeader(info: info, compact: page > 1),
              const SizedBox(height: ReportLayout.gap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final card in cards) ...[
                      SizedBox(
                        height: ReportLayout.height(card),
                        child: ClipRect(
                          child: _ReportCard(card: card, info: info),
                        ),
                      ),
                      const SizedBox(height: ReportLayout.gap),
                    ],
                  ],
                ),
              ),
              _ReportFooter(info: info, page: page, pages: pages),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReportHeader extends StatelessWidget {
  const _ReportHeader({required this.info, this.compact = false});

  final InsightReportInfo info;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: info.accent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Center(
            child: Text(
              'D',
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Dhadda',
                style: AppType.title.copyWith(
                  fontSize: 32,
                  fontWeight: FontWeight.w700,
                  color: DesignTokens.lightText,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                info.filterLine,
                style: AppType.caption.copyWith(
                  fontSize: 18,
                  color: DesignTokens.lightTextTwo,
                ),
              ),
              if (!compact) ...[
                const SizedBox(height: 4),
                Text(
                  info.compareLine,
                  style: AppType.caption.copyWith(
                    fontSize: 18,
                    color: DesignTokens.lightTextTwo,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ReportFooter extends StatelessWidget {
  const _ReportFooter({
    required this.info,
    required this.page,
    required this.pages,
  });

  final InsightReportInfo info;
  final int page;
  final int pages;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            'Generated by Dhadda',
            style: AppType.caption.copyWith(
              fontSize: 16,
              color: DesignTokens.lightTextThree,
            ),
          ),
        ),
        Text(
          '${dayStr(info.generatedAt)}   $page / $pages',
          style: AppType.caption.copyWith(
            fontSize: 16,
            color: DesignTokens.lightTextThree,
          ),
        ),
      ],
    );
  }
}

class _ReportSummary extends StatelessWidget {
  const _ReportSummary({required this.info});

  final InsightReportInfo info;

  @override
  Widget build(BuildContext context) {
    final d = info.data;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Spent · ${d.periodLabel}',
            style: AppType.caption.copyWith(
              fontSize: 18,
              color: DesignTokens.lightTextTwo,
            ),
          ),
          const SizedBox(height: 8),
          _ReportMoney(
            text: info.amount(d.spend),
            style: AppType.heroAmount.copyWith(
              fontSize: 60,
              color: DesignTokens.lightExpense,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            info.compareLine,
            style: AppType.caption.copyWith(
              fontSize: 18,
              color: DesignTokens.lightTextTwo,
            ),
          ),
          const SizedBox(height: 24),
          const Divider(height: 1, color: DesignTokens.lightHairline),
          const SizedBox(height: 20),
          Row(
            children: [
              _stat('Income', info.amount(d.income), DesignTokens.lightIncome),
              _stat('Net', info.amount(d.net), d.net < 0 ? DesignTokens.lightExpense : DesignTokens.lightIncome),
              if (d.income > 0)
                _stat(
                  'Saved',
                  '${(d.savingRate * 100).round()}%',
                  DesignTokens.lightText,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stat(String label, String value, Color color) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppType.caption.copyWith(
            fontSize: 16,
            color: DesignTokens.lightTextTwo,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppType.statValue.copyWith(fontSize: 22, color: color),
        ),
      ],
    ),
  );
}

class _ReportMoney extends StatelessWidget {
  const _ReportMoney({required this.text, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text(text, maxLines: 1, style: style),
  );
}

Widget _card({required Widget child}) => Container(
  width: double.infinity,
  padding: const EdgeInsets.all(28),
  decoration: BoxDecoration(
    color: DesignTokens.lightSurface,
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: DesignTokens.lightHairline),
  ),
  child: child,
);

Widget _title(String title) => Text(
  title,
  style: AppType.title.copyWith(
    fontSize: 22,
    fontWeight: FontWeight.w600,
    color: DesignTokens.lightText,
  ),
);

class _ReportCard extends StatelessWidget {
  const _ReportCard({required this.card, required this.info});

  final InsightCard card;
  final InsightReportInfo info;

  @override
  Widget build(BuildContext context) {
    final d = info.data;
    switch (card) {
      case InsightCard.summary:
        return const SizedBox.shrink();
      case InsightCard.highlights:
        return _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title('Highlights'),
              const SizedBox(height: 16),
              for (final line in d.highlights) ...[
                Row(
                  children: [
                    Icon(Icons.auto_awesome, size: 18, color: info.accent),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        line,
                        style: AppType.body.copyWith(
                          fontSize: 18,
                          color: DesignTokens.lightText,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        );
      case InsightCard.cashFlow:
        return _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title('Cash flow'),
              const SizedBox(height: 16),
              Expanded(
                child: _ReportBars(
                  buckets: d.buckets,
                  hidden: info.hidden,
                  accent: info.accent,
                ),
              ),
            ],
          ),
        );
      case InsightCard.whereItWent:
        final entries = d.byCategory.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        return _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title('Where it went'),
              const SizedBox(height: 12),
              Expanded(
                child: Row(
                  children: [
                    SizedBox(
                      width: 190,
                      height: 190,
                      child: _Donut(values: entries.map((e) => e.value).toList(), categories: d.categories),
                    ),
                    const SizedBox(width: 24),
                    Expanded(
                      child: Column(
                        children: [
                          for (final e in entries.take(5))
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 5),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      d.categories
                                          .where((c) => c.id == e.key)
                                          .firstOrNull?.name ?? 'Other',
                                      style: AppType.body.copyWith(fontSize: 17),
                                    ),
                                  ),
                                  Text(
                                    info.amount(e.value),
                                    style: AppType.amount.copyWith(fontSize: 17),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      case InsightCard.trend:
        return _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title('Spending trend'),
              const SizedBox(height: 12),
              Expanded(
                child: _ReportTrend(
                  current: d.buckets,
                  previous: d.previousBuckets,
                  showAxis: !info.hidden,
                ),
              ),
            ],
          ),
        );
      case InsightCard.forecast:
        return _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title('Month-end forecast'),
              const SizedBox(height: 12),
              _ReportMoney(
                text: info.amount(d.projected ?? d.spend),
                style: AppType.statValue.copyWith(fontSize: 34),
              ),
              const SizedBox(height: 8),
              Text(
                'Daily average ${info.amount(d.averagePerDay)}',
                style: AppType.caption.copyWith(
                  fontSize: 18,
                  color: DesignTokens.lightTextTwo,
                ),
              ),
            ],
          ),
        );
      case InsightCard.movers:
        return _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title('Category movers'),
              const SizedBox(height: 12),
              for (final m in d.movers)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Icon(
                        d.categories
                            .where((c) => c.id == m.id)
                            .firstOrNull?.iconData ?? Icons.category,
                        size: 20,
                        color: Color(m.color),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text(m.name, style: AppType.body.copyWith(fontSize: 18))),
                      Text(
                        '${m.change! < 0 ? '↓' : '↑'} '
                        '${(m.change!.abs() * 100).round()}%',
                        style: AppType.amount.copyWith(
                          fontSize: 18,
                          color: m.change! < 0
                              ? DesignTokens.lightIncome
                              : DesignTokens.lightExpense,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      case InsightCard.howYouPay:
        final entries = d.byPayment.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        return _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title('How you pay'),
              const SizedBox(height: 16),
              _PaymentBar(totals: entries.map((e) => e.value).toList()),
              const SizedBox(height: 16),
              for (var i = 0; i < entries.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: _paymentColors[i % _paymentColors.length],
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _modeLabel(entries[i].key),
                          style: AppType.body.copyWith(fontSize: 17),
                        ),
                      ),
                      Text(
                        d.spend > 0
                            ? '${(entries[i].value / d.spend * 100).round()}%'
                            : '0%',
                        style: AppType.caption.copyWith(fontSize: 16),
                      ),
                      const SizedBox(width: 20),
                      Text(
                        info.amount(entries[i].value),
                        style: AppType.amount.copyWith(fontSize: 17),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      case InsightCard.rhythm:
        return _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title('Monthly rhythm'),
              const SizedBox(height: 8),
              Text(
                'Average saved per month ${info.amount(d.averageSavedPerMonth)}'
                '   ·   ${(d.savingRate * 100).round()}% saved',
                style: AppType.caption.copyWith(
                  fontSize: 18,
                  color: DesignTokens.lightTextTwo,
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: _ReportBars(
                  buckets: d.rhythmBuckets,
                  hidden: info.hidden,
                  accent: info.accent,
                ),
              ),
            ],
          ),
        );
      case InsightCard.loans:
        final settled = info.toReceive == 0 && info.toReturn == 0;
        return _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title('Money on loan'),
              const SizedBox(height: 16),
              if (settled)
                Text(
                  'All settled. Nothing to receive or return.',
                  style: AppType.body.copyWith(
                    fontSize: 18,
                    color: DesignTokens.lightTextTwo,
                  ),
                )
              else ...[
                _loanRow('To receive', info.toReceive),
                _loanRow('To return', info.toReturn),
              ],
            ],
          ),
        );
      case InsightCard.largest:
        return _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title('Largest expenses'),
              const SizedBox(height: 8),
              for (final t in d.topExpenses.take(5))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          t.note.isEmpty
                              ? d.categories
                                  .where((c) => c.id == t.categoryId)
                                  .firstOrNull?.name ?? 'Expense'
                              : t.note,
                          style: AppType.body.copyWith(fontSize: 17),
                        ),
                      ),
                      Text(
                        dayStr(t.dateTime),
                        style: AppType.caption.copyWith(
                          fontSize: 16,
                          color: DesignTokens.lightTextTwo,
                        ),
                      ),
                      const SizedBox(width: 20),
                      Text(
                        info.amount(t.amount),
                        style: AppType.amount.copyWith(
                          fontSize: 17,
                          color: DesignTokens.lightExpense,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      case InsightCard.topNotes:
        final notes = d.byNote.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        return _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title('Top notes'),
              const SizedBox(height: 12),
              for (final e in notes.take(5))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(child: Text(e.key, style: AppType.body.copyWith(fontSize: 17))),
                      Text(info.amount(e.value), style: AppType.amount.copyWith(fontSize: 17)),
                    ],
                  ),
                ),
            ],
          ),
        );
      case InsightCard.weekday:
        return _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title('Weekday pattern'),
              const SizedBox(height: 16),
              Expanded(child: _WeekdayBars(values: d.byWeekday)),
            ],
          ),
        );
      case InsightCard.incomeSources:
        final sources = d.byIncomeSource.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        return _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title('Income sources'),
              const SizedBox(height: 12),
              for (final e in sources.take(5))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(child: Text(e.key, style: AppType.body.copyWith(fontSize: 17))),
                      Text(info.amount(e.value), style: AppType.amount.copyWith(fontSize: 17)),
                    ],
                  ),
                ),
            ],
          ),
        );
      case InsightCard.personalBusiness:
        return _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title('Personal vs Business'),
              const SizedBox(height: 12),
              for (final e in d.byLedger.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Expanded(child: Text(e.key, style: AppType.body.copyWith(fontSize: 17))),
                      Text(info.amount(e.value), style: AppType.amount.copyWith(fontSize: 17)),
                    ],
                  ),
                ),
            ],
          ),
        );
      case InsightCard.noSpend:
        return _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title('No-spend days'),
              const SizedBox(height: 16),
              Text(
                '${d.totalDays - d.spendDays} no-spend days',
                style: AppType.statValue.copyWith(fontSize: 28),
              ),
              const SizedBox(height: 8),
              Text(
                'Longest streak ${d.longestNoSpendStreak} days',
                style: AppType.caption.copyWith(fontSize: 18),
              ),
            ],
          ),
        );
      case InsightCard.recurring:
        final notes = d.byNote.entries.where((e) => e.value > 0).toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        return _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title('Recurring spends'),
              const SizedBox(height: 12),
              for (final e in notes.take(4))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(child: Text(e.key, style: AppType.body.copyWith(fontSize: 17))),
                      Text(info.amount(e.value), style: AppType.amount.copyWith(fontSize: 17)),
                    ],
                  ),
                ),
            ],
          ),
        );
      case InsightCard.biggestDay:
        final big = d.biggestDay;
        return _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title('Biggest day'),
              const SizedBox(height: 16),
              Text(
                big == null ? 'No spending yet.' : dayStr(big.day),
                style: AppType.statValue.copyWith(fontSize: 26),
              ),
              if (big != null)
                Text(
                  info.amount(big.amount),
                  style: AppType.amount.copyWith(
                    fontSize: 20,
                    color: DesignTokens.lightExpense,
                  ),
                ),
            ],
          ),
        );
      case InsightCard.loanAgeing:
        return _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title('Loan ageing'),
              const SizedBox(height: 16),
              Text(
                'Oldest open loan shown on the Lent tab.',
                style: AppType.body.copyWith(
                  fontSize: 18,
                  color: DesignTokens.lightTextTwo,
                ),
              ),
            ],
          ),
        );
      case InsightCard.events:
        final events = d.byEvent.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        return _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title('Events totals'),
              const SizedBox(height: 12),
              for (final e in events.take(5))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(child: Text(e.key, style: AppType.body.copyWith(fontSize: 17))),
                      Text(info.amount(e.value), style: AppType.amount.copyWith(fontSize: 17)),
                    ],
                  ),
                ),
            ],
          ),
        );
    }
  }

  Widget _loanRow(String label, double value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      children: [
        Expanded(child: Text(label, style: AppType.body.copyWith(fontSize: 18))),
        Text(info.amount(value), style: AppType.statValue.copyWith(fontSize: 20)),
      ],
    ),
  );
}

const _paymentColors = [
  Color(0xFF4E6EA8),
  Color(0xFFB7793D),
  Color(0xFF8C5BA8),
  Color(0xFF4C8A6B),
  Color(0xFF9C5963),
];

String _modeLabel(String mode) => switch (mode) {
  'cash' => 'Cash',
  'bank' => 'Bank',
  'card' => 'Card',
  'ewallet' => 'E-wallet',
  _ => 'Other',
};

class _PaymentBar extends StatelessWidget {
  const _PaymentBar({required this.totals});

  final List<double> totals;

  @override
  Widget build(BuildContext context) {
    final sum = totals.fold<double>(0, (s, v) => s + v);
    if (sum <= 0) return const SizedBox(height: 12);
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        height: 18,
        child: Row(
          children: [
            for (var i = 0; i < totals.length; i++)
              Expanded(
                flex: math.max(1, (totals[i] / sum * 10000).round()),
                child: ColoredBox(
                  color: _paymentColors[i % _paymentColors.length],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ReportBars extends StatelessWidget {
  const _ReportBars({
    required this.buckets,
    required this.hidden,
    required this.accent,
  });

  final List<InsightBucket> buckets;
  final bool hidden;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    if (buckets.isEmpty) {
      return Center(
        child: Text(
          'No activity in this period.',
          style: AppType.caption.copyWith(
            fontSize: 18,
            color: DesignTokens.lightTextTwo,
          ),
        ),
      );
    }
    final max = buckets.fold<double>(
      1,
      (m, b) => math.max(m, math.max(b.spend, b.income)),
    );
    return Column(
      children: [
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final b in buckets)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Container(
                              width: 18,
                              height: math.max(2, b.spend / max * 150),
                              decoration: BoxDecoration(
                                color: DesignTokens.lightExpense,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(3),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Container(
                              width: 18,
                              height: math.max(2, b.income / max * 150),
                              decoration: BoxDecoration(
                                color: DesignTokens.lightIncome,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(3),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _bucketLabel(b),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.caption.copyWith(fontSize: 14),
                        ),
                        if (!hidden)
                          Text(
                            money(b.spend),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.caption.copyWith(
                              fontSize: 12,
                              color: DesignTokens.lightTextTwo,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  String _bucketLabel(InsightBucket b) =>
      appTrendMonthShort(b.start);
}

class _ReportTrend extends StatelessWidget {
  const _ReportTrend({
    required this.current,
    required this.previous,
    required this.showAxis,
  });

  final List<InsightBucket> current;
  final List<InsightBucket> previous;
  final bool showAxis;

  @override
  Widget build(BuildContext context) {
    final points = current.map((b) => b.spend).toList();
    final faint = previous.map((b) => b.spend).toList();
    if (points.isEmpty) {
      return Center(
        child: Text(
          'No trend data in this period.',
          style: AppType.caption.copyWith(
            fontSize: 18,
            color: DesignTokens.lightTextTwo,
          ),
        ),
      );
    }
    return CustomPaint(
      painter: _TrendPainter(
        points: points,
        previous: faint,
        showAxis: showAxis,
      ),
      child: const SizedBox.expand(),
    );
  }
}

class _TrendPainter extends CustomPainter {
  const _TrendPainter({
    required this.points,
    required this.previous,
    required this.showAxis,
  });

  final List<double> points;
  final List<double> previous;
  final bool showAxis;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final max = math.max(
      1.0,
      points.fold<double>(0, (m, v) => math.max(m, v)),
    );
    List<Offset> offsets(List<double> values) => [
      for (var i = 0; i < values.length; i++)
        Offset(
          size.width * (values.length == 1 ? 0.5 : i / (values.length - 1)),
          size.height - 30 - values[i] / max * (size.height - 60),
        ),
    ];
    if (previous.isNotEmpty) {
      final faint = Paint()
        ..color = DesignTokens.lightTextThree.withValues(alpha: 0.5)
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke;
      final path = Path()..addPolygon(offsets(previous), false);
      canvas.drawPath(
        _dashed(path),
        faint,
      );
    }
    final solid = Paint()
      ..color = DesignTokens.lightExpense
      ..strokeWidth = 5
      ..style = PaintingStyle.stroke;
    canvas.drawPath(Path()..addPolygon(offsets(points), false), solid);
    if (showAxis) {
      final textPainter = TextPainter(
        text: TextSpan(
          text: '0',
          style: AppType.caption.copyWith(
            fontSize: 13,
            color: DesignTokens.lightTextTwo,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      textPainter.paint(canvas, Offset(0, size.height - textPainter.height));
    }
  }

  Path _dashed(Path path) {
    final result = Path();
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = distance + 10;
        result.addPath(
          metric.extractPath(distance, math.min(end, metric.length)),
          Offset.zero,
        );
        distance = end + 8;
      }
    }
    return result;
  }

  @override
  bool shouldRepaint(covariant _TrendPainter old) =>
      old.points != points || old.previous != previous || old.showAxis != showAxis;
}

class _WeekdayBars extends StatelessWidget {
  const _WeekdayBars({required this.values});

  final List<double> values;

  @override
  Widget build(BuildContext context) {
    final max = values.fold<double>(1, (m, v) => math.max(m, v));
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Container(
                    width: 24,
                    height: math.max(2, values[i] / max * 130),
                    decoration: const BoxDecoration(
                      color: DesignTokens.lightAccent,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(3),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    const ['S', 'M', 'T', 'W', 'T', 'F', 'S'][i],
                    style: AppType.caption.copyWith(fontSize: 14),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _Donut extends StatelessWidget {
  const _Donut({required this.values, required this.categories});

  final List<double> values;
  final List<Category> categories;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _DonutPainter(values: values, categories: categories),
  );
}

class _DonutPainter extends CustomPainter {
  const _DonutPainter({required this.values, required this.categories});

  final List<double> values;
  final List<Category> categories;

  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold<double>(0, (s, v) => s + v);
    if (total <= 0) return;
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height / 2),
      radius: size.width / 2 - 10,
    );
    var start = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      final sweep = values[i] / total * math.pi * 2;
      canvas.drawArc(
        rect,
        start + 0.01,
        math.max(0, sweep - 0.02),
        false,
        Paint()
          ..color = i < categories.length
              ? categories[i].colorValue
              : DesignTokens.lightTextThree
          ..style = PaintingStyle.stroke
          ..strokeWidth = 20,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) =>
      old.values != values || old.categories != categories;
}

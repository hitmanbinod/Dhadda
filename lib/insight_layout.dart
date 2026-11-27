import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Cards shown on the Insights page. The first eleven are on by default;
/// the rest are opt-in from Customize insights.
enum InsightCard {
  highlights,
  summary,
  cashFlow,
  whereItWent,
  trend,
  forecast,
  movers,
  howYouPay,
  rhythm,
  loans,
  largest,
  topNotes,
  weekday,
  incomeSources,
  personalBusiness,
  noSpend,
  recurring,
  biggestDay,
  loanAgeing,
  events;

  String get id => switch (this) {
    InsightCard.highlights => 'highlights',
    InsightCard.summary => 'summary',
    InsightCard.cashFlow => 'cashFlow',
    InsightCard.whereItWent => 'whereItWent',
    InsightCard.trend => 'trend',
    InsightCard.forecast => 'forecast',
    InsightCard.movers => 'movers',
    InsightCard.howYouPay => 'howYouPay',
    InsightCard.rhythm => 'rhythm',
    InsightCard.loans => 'loans',
    InsightCard.largest => 'largest',
    InsightCard.topNotes => 'topNotes',
    InsightCard.weekday => 'weekday',
    InsightCard.incomeSources => 'incomeSources',
    InsightCard.personalBusiness => 'personalBusiness',
    InsightCard.noSpend => 'noSpend',
    InsightCard.recurring => 'recurring',
    InsightCard.biggestDay => 'biggestDay',
    InsightCard.loanAgeing => 'loanAgeing',
    InsightCard.events => 'events',
  };

  String get title => switch (this) {
    InsightCard.highlights => 'Highlights',
    InsightCard.summary => 'Summary',
    InsightCard.cashFlow => 'Cash flow',
    InsightCard.whereItWent => 'Where it went',
    InsightCard.trend => 'Spending trend',
    InsightCard.forecast => 'Month-end forecast',
    InsightCard.movers => 'Category movers',
    InsightCard.howYouPay => 'How you pay',
    InsightCard.rhythm => 'Monthly rhythm',
    InsightCard.loans => 'Money on loan',
    InsightCard.largest => 'Largest expenses',
    InsightCard.topNotes => 'Top notes',
    InsightCard.weekday => 'Weekday pattern',
    InsightCard.incomeSources => 'Income sources',
    InsightCard.personalBusiness => 'Personal vs Business',
    InsightCard.noSpend => 'No-spend days',
    InsightCard.recurring => 'Recurring spends',
    InsightCard.biggestDay => 'Biggest day',
    InsightCard.loanAgeing => 'Loan ageing',
    InsightCard.events => 'Events totals',
  };

  String get description => switch (this) {
    InsightCard.highlights => 'Plain-language notes from your data.',
    InsightCard.summary => 'Spent, income, net and savings rate.',
    InsightCard.cashFlow => 'Income and spending over time.',
    InsightCard.whereItWent => 'Donut and ranked categories.',
    InsightCard.trend => 'This period against the previous one.',
    InsightCard.forecast => 'Projected total and daily average.',
    InsightCard.movers => 'Categories that rose or fell.',
    InsightCard.howYouPay => 'A stacked bar by payment method.',
    InsightCard.rhythm => 'Monthly saving habit over six months.',
    InsightCard.loans => 'What you owe and what is owed to you.',
    InsightCard.largest => 'Your five biggest expenses.',
    InsightCard.topNotes => 'Repeated notes, added up.',
    InsightCard.weekday => 'Spending across seven days.',
    InsightCard.incomeSources => 'Where money came from.',
    InsightCard.personalBusiness => 'Split across all your accounts.',
    InsightCard.noSpend => 'Days with no spending and the longest run.',
    InsightCard.recurring => 'Notes that repeat from month to month.',
    InsightCard.biggestDay => 'The single highest-spend day.',
    InsightCard.loanAgeing => 'Oldest open loan.',
    InsightCard.events => 'Spending by event.',
  };

  bool get defaultVisible => index <= InsightCard.largest.index;
}

InsightCard? insightCardFromId(String id) {
  for (final card in InsightCard.values) {
    if (card.id == id) return card;
  }
  return null;
}

@immutable
class InsightCardSetting {
  const InsightCardSetting({required this.card, required this.visible});

  final InsightCard card;
  final bool visible;

  InsightCardSetting copyWith({bool? visible}) =>
      InsightCardSetting(card: card, visible: visible ?? this.visible);

  Map<String, Object> toJson() => {'id': card.id, 'visible': visible};

  @override
  bool operator ==(Object other) =>
      other is InsightCardSetting && other.card == card && other.visible == visible;

  @override
  int get hashCode => Object.hash(card, visible);
}

List<InsightCardSetting> defaultInsightLayout() => [
  for (final card in InsightCard.values)
    InsightCardSetting(card: card, visible: card.defaultVisible),
];

/// Unknown ids are dropped and newly introduced cards appended hidden, so a
/// saved layout never breaks after an update.
List<InsightCardSetting> normalizeInsightLayout(
  Iterable<InsightCardSetting> input,
) {
  final seen = <InsightCard>{};
  final result = <InsightCardSetting>[];
  for (final setting in input) {
    if (seen.add(setting.card)) result.add(setting);
  }
  for (final card in InsightCard.values) {
    if (seen.add(card)) {
      result.add(InsightCardSetting(card: card, visible: false));
    }
  }
  return result;
}

List<InsightCardSetting> decodeInsightLayout(String? raw) {
  if (raw == null || raw.trim().isEmpty) return defaultInsightLayout();
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return defaultInsightLayout();
    final result = <InsightCardSetting>[];
    for (final item in decoded) {
      if (item is! Map) continue;
      final card = insightCardFromId('${item['id'] ?? ''}');
      if (card != null) {
        result.add(
          InsightCardSetting(card: card, visible: item['visible'] == true),
        );
      }
    }
    if (result.isEmpty) return defaultInsightLayout();
    return normalizeInsightLayout(result);
  } catch (_) {
    return defaultInsightLayout();
  }
}

String encodeInsightLayout(Iterable<InsightCardSetting> layout) => jsonEncode([
  for (final setting in normalizeInsightLayout(layout)) setting.toJson(),
]);

List<InsightCardSetting> moveInsightCard(
  List<InsightCardSetting> layout,
  int oldIndex,
  int newIndex,
) {
  final next = [...layout];
  if (oldIndex < 0 || oldIndex >= next.length) return next;
  final target = newIndex > oldIndex ? newIndex - 1 : newIndex;
  final moved = next.removeAt(oldIndex);
  next.insert(target.clamp(0, next.length), moved);
  return next;
}

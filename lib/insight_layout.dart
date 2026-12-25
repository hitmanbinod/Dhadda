import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Cards shown on the Insights page. The first nine are on by default; the
/// rest are opt-in from Customize insights (movers and loans stay on by default
/// but can be hidden there).
enum InsightCard {
  summary,
  cashFlow,
  calendar,
  whereItWent,
  trend,
  movers,
  rhythm,
  loans,
  largest,
  howYouPay,
  topNotes,
  topMerchants,
  weekday,
  incomeSources,
  personalBusiness,
  noSpend,
  recurring,
  biggestDay,
  loanAgeing,
  events;

  String get id => switch (this) {
    InsightCard.summary => 'summary',
    InsightCard.cashFlow => 'cashFlow',
    InsightCard.calendar => 'calendar',
    InsightCard.whereItWent => 'whereItWent',
    InsightCard.trend => 'trend',
    InsightCard.movers => 'movers',
    InsightCard.rhythm => 'rhythm',
    InsightCard.loans => 'loans',
    InsightCard.largest => 'largest',
    InsightCard.howYouPay => 'howYouPay',
    InsightCard.topNotes => 'topNotes',
    InsightCard.topMerchants => 'topMerchants',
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
    InsightCard.summary => 'Summary',
    InsightCard.cashFlow => 'Cash flow',
    InsightCard.calendar => 'Calendar',
    InsightCard.whereItWent => 'Where it went',
    InsightCard.trend => 'Spending trend',
    InsightCard.movers => 'Category movers',
    InsightCard.rhythm => 'Monthly rhythm',
    InsightCard.loans => 'Money on loan',
    InsightCard.largest => 'Largest expenses',
    InsightCard.howYouPay => 'How you pay',
    InsightCard.topNotes => 'Top notes',
    InsightCard.topMerchants => 'Top merchants',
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
    InsightCard.summary => 'Spent, income, net and per-day average.',
    InsightCard.cashFlow => 'Income and spending over time.',
    InsightCard.calendar => 'What you spent each day, and bills due.',
    InsightCard.whereItWent => 'Half ring and ranked categories.',
    InsightCard.trend => 'Cumulative spend over the selected range.',
    InsightCard.movers => 'Categories that rose or fell (Compare only).',
    InsightCard.rhythm => 'Average net and spending over six months.',
    InsightCard.loans => 'What you owe and what is owed to you.',
    InsightCard.largest => 'Your five biggest expenses.',
    InsightCard.howYouPay => 'Amounts and entries by payment method.',
    InsightCard.topNotes => 'Repeated notes, added up.',
    InsightCard.topMerchants => 'Spending by merchant.',
    InsightCard.weekday => 'Spending across seven days.',
    InsightCard.incomeSources => 'Where money came from.',
    InsightCard.personalBusiness => 'Split across all your accounts.',
    InsightCard.noSpend => 'Days with no spending and the longest run.',
    InsightCard.recurring => 'Notes that repeat from month to month.',
    InsightCard.biggestDay => 'The single highest-spend day.',
    InsightCard.loanAgeing => 'Oldest open loan.',
    InsightCard.events => 'Spending by event.',
  };

  bool get defaultVisible =>
      index <= InsightCard.largest.index ||
      this == InsightCard.movers ||
      this == InsightCard.loans ||
      this == InsightCard.topMerchants;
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
      other is InsightCardSetting &&
      other.card == card &&
      other.visible == visible;

  @override
  int get hashCode => Object.hash(card, visible);
}

List<InsightCardSetting> defaultInsightLayout() => [
  for (final card in InsightCard.values)
    InsightCardSetting(card: card, visible: card.defaultVisible),
];

/// Unknown ids are dropped and newly introduced cards appended with their
/// default visibility, so a saved layout never breaks after an update. The
/// calendar is the one exception: it joins right after Cash flow.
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
      final setting = InsightCardSetting(
        card: card,
        visible: card.defaultVisible,
      );
      // Cash flow comes first in the enum, so it is in the list by now.
      if (card == InsightCard.calendar) {
        final after = result.indexWhere((s) => s.card == InsightCard.cashFlow);
        result.insert(after + 1, setting);
      } else {
        result.add(setting);
      }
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

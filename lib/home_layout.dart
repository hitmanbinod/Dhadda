import 'dart:convert';

/// Sections the Home dashboard can show, in the order they appear by
/// default. The profile header and month title are fixed and never part of
/// this list; Balance is locked to the top.
enum HomeSection {
  balance,
  stats,
  safeToSpend,
  categories,
  budgets,
  events,
  recent,
  todayRing,
  rhythm,
  forecast,
  comingUp,
  goals,
  toSettle,
  calendar,
}

/// Section copy and defaults used by Home and the Edit Home screen.
extension HomeSectionInfo on HomeSection {
  String get id => switch (this) {
    HomeSection.balance => 'balance',
    HomeSection.stats => 'stats',
    HomeSection.safeToSpend => 'safeToSpend',
    HomeSection.categories => 'categories',
    HomeSection.budgets => 'budgets',
    HomeSection.events => 'events',
    HomeSection.recent => 'recent',
    HomeSection.todayRing => 'todayRing',
    HomeSection.rhythm => 'rhythm',
    HomeSection.forecast => 'forecast',
    HomeSection.comingUp => 'comingUp',
    HomeSection.goals => 'goals',
    HomeSection.toSettle => 'toSettle',
    HomeSection.calendar => 'calendar',
  };

  String get title => switch (this) {
    HomeSection.balance => 'Balance',
    HomeSection.stats => 'Stats',
    HomeSection.safeToSpend => 'Safe to spend',
    HomeSection.categories => 'Categories',
    HomeSection.budgets => 'Budgets',
    HomeSection.events => 'Events',
    HomeSection.recent => 'Recent',
    HomeSection.todayRing => 'Today',
    HomeSection.rhythm => 'Daily rhythm',
    HomeSection.forecast => 'Forecast',
    HomeSection.comingUp => 'Coming up',
    HomeSection.goals => 'Goals',
    HomeSection.toSettle => 'To settle',
    HomeSection.calendar => 'Spending calendar',
  };

  String get description => switch (this) {
    HomeSection.balance => 'Your month balance, with the hide eye.',
    HomeSection.stats => 'Spent, income and lent out at a glance.',
    HomeSection.safeToSpend => 'What you can spend per day this month.',
    HomeSection.categories => 'Chart and category breakdown.',
    HomeSection.budgets => 'Only appears when a category has a budget.',
    HomeSection.events => 'This month’s event groups.',
    HomeSection.recent => 'Latest entries with edit and swipe to delete.',
    HomeSection.todayRing => 'Today’s spending against a daily allowance.',
    HomeSection.rhythm => 'One bar per day; tap a day to open History.',
    HomeSection.forecast => 'Where this month is heading, bills included.',
    HomeSection.comingUp => 'Bills due in the next 14 days.',
    HomeSection.goals => 'The savings goal nearest its date.',
    HomeSection.toSettle => 'What people owe you and what you owe.',
    HomeSection.calendar => 'This week and the month, a dot for each day.',
  };

  bool get defaultVisible => switch (this) {
    HomeSection.todayRing ||
    HomeSection.rhythm ||
    HomeSection.forecast ||
    HomeSection.comingUp ||
    HomeSection.goals ||
    HomeSection.toSettle ||
    HomeSection.calendar => false,
    _ => true,
  };

  /// The small cards that can share one place on Home, the card stack.
  bool get stacks => switch (this) {
    HomeSection.safeToSpend ||
    HomeSection.todayRing ||
    HomeSection.rhythm ||
    HomeSection.forecast ||
    HomeSection.comingUp ||
    HomeSection.goals ||
    HomeSection.toSettle ||
    HomeSection.calendar => true,
    _ => false,
  };

  /// Balance cannot be hidden or moved from the top.
  bool get locked => this == HomeSection.balance;
}

HomeSection? homeSectionFromId(String id) {
  for (final section in HomeSection.values) {
    if (section.id == id) return section;
  }
  return null;
}

/// One persisted row in the Home layout.
class HomeSectionSetting {
  final HomeSection section;
  final bool visible;

  /// In the card stack. Such a card is always visible.
  final bool stacked;

  const HomeSectionSetting({
    required this.section,
    required this.visible,
    this.stacked = false,
  });

  /// A card that is hidden leaves the stack too.
  HomeSectionSetting copyWith({bool? visible, bool? stacked}) {
    final shown = visible ?? this.visible;
    return HomeSectionSetting(
      section: section,
      visible: shown,
      stacked: shown && (stacked ?? this.stacked),
    );
  }

  Map<String, Object> toJson() => {
    'id': section.id,
    'visible': visible,
    if (stacked) 'stacked': true,
  };

  @override
  bool operator ==(Object other) =>
      other is HomeSectionSetting &&
      other.section == section &&
      other.visible == visible &&
      other.stacked == stacked;

  @override
  int get hashCode => Object.hash(section, visible, stacked);

  @override
  String toString() =>
      'HomeSectionSetting(${section.id}, $visible${stacked ? ', stacked' : ''})';
}

const _defaultOrder = [
  HomeSection.balance,
  HomeSection.stats,
  HomeSection.safeToSpend,
  HomeSection.categories,
  HomeSection.budgets,
  HomeSection.events,
  HomeSection.recent,
  HomeSection.todayRing,
  HomeSection.rhythm,
  HomeSection.forecast,
  HomeSection.comingUp,
  HomeSection.goals,
  HomeSection.toSettle,
  HomeSection.calendar,
];

/// Clean first-run layout: header, balance, stats, categories, events, recent.
/// Budgets and Events render only when they have content, so every event
/// tagged this month gets its own group. This affects new installs and Reset
/// to default only — a saved layout is decoded as stored, apart from
/// [normalizeHomeLayout] adding "Safe to spend".
List<HomeSectionSetting> defaultHomeLayout() => [
  for (final section in _defaultOrder)
    HomeSectionSetting(section: section, visible: section.defaultVisible),
];

/// Keeps Balance first and visible, drops duplicates, and appends sections
/// that are absent from a saved layout as hidden (so a later version can add
/// a section without surprising existing users). "Safe to spend" is the
/// exception: missing, it is added visible right after Stats.
List<HomeSectionSetting> normalizeHomeLayout(
  Iterable<HomeSectionSetting> input,
) {
  final seen = <HomeSection>{};
  final rest = <HomeSectionSetting>[];
  for (final setting in input) {
    final section = setting.section;
    if (section == HomeSection.balance) continue;
    if (!seen.add(section)) continue;
    rest.add(setting);
  }
  if (seen.add(HomeSection.safeToSpend)) {
    // After Stats, or first when the layout has no Stats row.
    rest.insert(
      rest.indexWhere((s) => s.section == HomeSection.stats) + 1,
      const HomeSectionSetting(section: HomeSection.safeToSpend, visible: true),
    );
  }
  for (final section in HomeSection.values) {
    if (section == HomeSection.balance || seen.contains(section)) continue;
    rest.add(HomeSectionSetting(section: section, visible: false));
  }
  return [
    const HomeSectionSetting(section: HomeSection.balance, visible: true),
    ..._stackTogether(rest),
  ];
}

/// The stack is one place: its cards stand together where the first one is.
List<HomeSectionSetting> _stackTogether(List<HomeSectionSetting> rows) {
  bool isIn(HomeSectionSetting s) => s.stacked && s.section.stacks;
  final at = rows.indexWhere(isIn);
  return [
    for (final (i, s) in rows.indexed) ...[
      if (i == at)
        for (final c in rows)
          if (isIn(c)) c.copyWith(visible: true),
      if (!isIn(s)) s.stacked ? s.copyWith(stacked: false) : s,
    ],
  ];
}

/// The cards of the stack, in order.
List<HomeSection> homeStackOf(Iterable<HomeSectionSetting> layout) => [
  for (final s in layout)
    if (s.stacked) s.section,
];

/// [layout] with exactly [stack] in the stack, in that order. The stack keeps
/// its place; a new one stands where its first card was. A card taken out
/// leaves Home, or gets a place of its own when [keep] is set.
List<HomeSectionSetting> withHomeStack(
  List<HomeSectionSetting> layout,
  List<HomeSection> stack, {
  bool keep = false,
}) {
  var at = layout.indexWhere((s) => s.stacked);
  if (at < 0 && stack.isNotEmpty) {
    at = layout.indexWhere((s) => s.section == stack.first);
  }
  return normalizeHomeLayout([
    for (final (i, s) in layout.indexed) ...[
      if (i == at)
        for (final section in stack)
          HomeSectionSetting(section: section, visible: true, stacked: true),
      if (!stack.contains(s.section))
        s.stacked ? HomeSectionSetting(section: s.section, visible: keep) : s,
    ],
  ]);
}

/// The layout as rows that move as one: every section, and the whole stack.
List<List<HomeSectionSetting>> homeRows(List<HomeSectionSetting> layout) {
  final rows = <List<HomeSectionSetting>>[];
  for (final s in layout) {
    if (s.stacked && rows.isNotEmpty && rows.last.first.stacked) {
      rows.last.add(s);
    } else {
      rows.add([s]);
    }
  }
  return rows;
}

/// Decodes `home_layout_v1`. Unknown ids are ignored; an absent or corrupt
/// layout falls back to the defaults.
List<HomeSectionSetting> decodeHomeLayout(String? raw) {
  if (raw == null || raw.trim().isEmpty) return defaultHomeLayout();
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return defaultHomeLayout();
    final settings = <HomeSectionSetting>[];
    for (final item in decoded) {
      if (item is! Map) continue;
      final section = homeSectionFromId('${item['id'] ?? ''}');
      if (section == null) continue;
      settings.add(
        HomeSectionSetting(
          section: section,
          visible: item['visible'] == true,
          stacked: item['visible'] == true && item['stacked'] == true,
        ),
      );
    }
    if (settings.isEmpty) return defaultHomeLayout();
    return normalizeHomeLayout(settings);
  } catch (_) {
    return defaultHomeLayout();
  }
}

String encodeHomeLayout(Iterable<HomeSectionSetting> layout) => jsonEncode([
  for (final setting in normalizeHomeLayout(layout)) setting.toJson(),
]);

/// Moves one of [homeRows] using ReorderableListView's `onReorderItem` indices, which
/// already account for the removed item. Balance is pinned at 0, so anything
/// dropped above it lands directly below it.
List<HomeSectionSetting> moveHomeSectionInLayout(
  List<HomeSectionSetting> layout,
  int oldIndex,
  int newIndex,
) {
  final rows = homeRows(layout);
  if (oldIndex <= 0 || oldIndex >= rows.length || rows.length < 2) {
    return [...layout];
  }
  final target = newIndex.clamp(1, rows.length - 1);
  rows.insert(target, rows.removeAt(oldIndex));
  return [for (final row in rows) ...row];
}

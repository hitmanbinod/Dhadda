import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_dates.dart';
import '../format.dart';
import '../insight_data.dart';
import '../insight_layout.dart';
import '../screens/edit_insights_screen.dart';
import '../store.dart';
import '../theme/app_spacing.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/top_bar_tokens.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/app_chip.dart';
import '../widgets/app_list_row.dart';
import '../widgets/app_screen.dart';
import '../widgets/collapsing_top_bar.dart';
import '../widgets/entry_actions.dart';
import '../widgets/history_filter_bar.dart';
import '../widgets/insight_export.dart';
import '../widgets/insight_report.dart';
import '../widgets/money_text.dart';
import '../widgets/page.dart' show kPageMaxWidth;
import '../widgets/menu_icons.dart';
import '../widgets/popup_menu.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/range_picker_dialog.dart';
import '../widgets/section_header.dart';

/// Insights: a calm, pill-driven read on the filtered entries. Every number
/// comes from one memoised pass ([computeInsightData]); this screen only
/// formats and arranges it.
class InsightsScreen extends StatefulWidget {
  final VoidCallback? onOpenSettings;
  final VoidCallback? onOpenLent;

  /// Opens History filtered to a tapped account (How you pay / Personal vs
  /// Business) or to a tapped category (Where it went).
  final ValueChanged<String>? onOpenAccount;
  final ValueChanged<String>? onOpenCategory;

  const InsightsScreen({
    super.key,
    this.onOpenSettings,
    this.onOpenLent,
    this.onOpenAccount,
    this.onOpenCategory,
  });

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  late InsightFilters _filters;

  final ScrollController _scrollCtrl = ScrollController();
  final ScrollController _pillCtrl = ScrollController();

  final GlobalKey _dateKey = GlobalKey();
  final GlobalKey _accountKey = GlobalKey();
  final GlobalKey _typeKey = GlobalKey();
  final GlobalKey _categoryKey = GlobalKey();
  final GlobalKey _paymentKey = GlobalKey();
  final GlobalKey _compareKey = GlobalKey();
  GlobalKey? _openMenuKey;

  DateTime? _customFrom;
  DateTime? _customTo;

  String _cacheKey = '';
  InsightData? _cached;

  OverlayEntry? _busyEntry;

  @override
  void initState() {
    super.initState();
    final store = context.read<ExpenseStore>();
    _filters = InsightFilters(
      account: store.allAccounts ? 'all' : store.currentLedgerId,
    );
  }

  @override
  void dispose() {
    _busyEntry?.remove();
    _scrollCtrl.dispose();
    _pillCtrl.dispose();
    super.dispose();
  }

  InsightData _data(ExpenseStore store, DateTime now) {
    final key = '${store.updatedAt}|${store.calendarSystem}|'
        '${now.year}-${now.month}-${now.day}|${_filters.key}|'
        '${_filters.compare.index}';
    if (_cached != null && key == _cacheKey) return _cached!;
    final data = computeInsightData(
      txns: store.transactions,
      filters: _filters,
      now: now,
      categories: store.categories,
      ledgers: store.ledgers(),
      ledgerOf: (t) =>
          t.ledgerId.isEmpty ? store.currentLedgerId : t.ledgerId,
    );
    _cached = data;
    _cacheKey = key;
    return data;
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final colors = AppColors.of(context);
    final now = DateTime.now();
    final data = _data(store, now);
    final hidden = store.hideBalance;
    final layout = store.insightLayout;

    return LayoutBuilder(
      builder: (context, constraints) {
        final hPad = math.max(
          Spacing.screen,
          (constraints.maxWidth - kPageMaxWidth) / 2,
        );
        final cards = <Widget>[];
        for (final setting in layout) {
          if (!setting.visible) continue;
          final widget = _cardFor(
            context,
            setting.card,
            store,
            data,
            colors,
            hidden,
          );
          if (widget == null) continue;
          if (cards.isNotEmpty) cards.add(const SizedBox(height: Spacing.xxl));
          cards.add(widget);
        }

        return AppScreen(
          controller: _scrollCtrl,
          title: const TopBarTitle('Insights'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _shareButton(context, store, data, colors),
              const SizedBox(width: Spacing.xs),
              SettingsAvatarButton.fromStore(
                store,
                onTap: widget.onOpenSettings,
                tapSize: TopBarTokens.trailingLayoutTapTarget,
              ),
            ],
          ),
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: DesignTokens.insightsTabsTop),
                    _pillRow(colors, store),
                    const SizedBox(height: Spacing.xl),
                    ...cards,
                    const SizedBox(height: Spacing.xl),
                    _customizeRow(colors),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // ---------------------------------------------------------------- pills

  Widget _pillRow(AppColors colors, ExpenseStore store) {
    return SingleChildScrollView(
      controller: _pillCtrl,
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _pill(
            anchorKey: _dateKey,
            colors: colors,
            label: _filters.dateLabel(DateTime.now()),
            active: true,
            leadingCalendar: true,
            items: [
              const HistoryMenuItem(value: 'month', label: 'This month'),
              const HistoryMenuItem(value: 'lastMonth', label: 'Last month'),
              const HistoryMenuItem(value: 'last3', label: 'Last 3 months'),
              const HistoryMenuItem(value: 'last6', label: 'Last 6 months'),
              const HistoryMenuItem(value: 'year', label: 'This year'),
              const HistoryMenuItem(value: 'fy', label: 'Current FY'),
              const HistoryMenuItem(value: 'all', label: 'All time'),
              const HistoryMenuItem(
                value: 'custom',
                label: 'Custom Range',
                dividerBefore: true,
              ),
            ],
            selected: _filters.date,
            onSelected: _onDate,
          ),
          const SizedBox(width: AppChip.gap),
          _pill(
            anchorKey: _accountKey,
            colors: colors,
            label: _accountLabel(store),
            active: _filters.account != 'all',
            alignRight: true,
            items: [
              const HistoryMenuItem(
                value: 'all',
                label: 'All accounts',
                icon: menuBankAllIcon,
              ),
              for (final l in store.ledgers())
                HistoryMenuItem(
                  value: l.id,
                  label: l.name,
                  icon: l.iconData,
                ),
            ],
            selected: _filters.account,
            onSelected: (v) => _update((f) => f.copyWith(account: v)),
          ),
          const SizedBox(width: AppChip.gap),
          _pill(
            anchorKey: _typeKey,
            colors: colors,
            label: switch (_filters.type) {
              'expense' => 'Expense',
              'income' => 'Income',
              _ => 'All',
            },
            active: _filters.type != 'all',
            items: const [
              HistoryMenuItem(value: 'all', label: 'All', icon: menuReceiptIcon),
              HistoryMenuItem(
                value: 'expense',
                label: 'Expense',
                icon: menuExpenseIcon,
              ),
              HistoryMenuItem(
                value: 'income',
                label: 'Income',
                icon: menuIncomeIcon,
              ),
            ],
            selected: _filters.type,
            onSelected: (v) => _update((f) => f.copyWith(type: v)),
          ),
          const SizedBox(width: AppChip.gap),
          _pill(
            anchorKey: _categoryKey,
            colors: colors,
            label: _filters.category == 'all'
                ? 'Category'
                : store.categoryOf(_filters.category).name,
            active: _filters.category != 'all',
            items: [
              const HistoryMenuItem(
                value: 'all',
                label: 'All categories',
                icon: menuAllIcon,
              ),
              for (final c in store.categories)
                HistoryMenuItem(
                  value: c.id,
                  label: c.name,
                  icon: c.iconData,
                  iconColor: c.colorValue,
                ),
            ],
            selected: _filters.category,
            onSelected: (v) => _update((f) => f.copyWith(category: v)),
          ),
          const SizedBox(width: AppChip.gap),
          _pill(
            anchorKey: _paymentKey,
            colors: colors,
            label: _paymentLabel,
            active: _filters.payment != 'all',
            items: [
              const HistoryMenuItem(
                value: 'all',
                label: 'All methods',
                icon: menuAllIcon,
              ),
              for (final m in _modes)
                HistoryMenuItem(
                  value: m.$1,
                  label: m.$2,
                  icon: menuPaymentIcon(m.$1),
                ),
            ],
            selected: _filters.payment,
            onSelected: (v) => _update((f) => f.copyWith(payment: v)),
          ),
        ],
      ),
    );
  }

  static const List<(String, String)> _modes = [
    ('cash', 'Cash'),
    ('bank', 'Bank'),
    ('card', 'Card'),
    ('ewallet', 'E-wallet'),
  ];

  String get _paymentLabel {
    if (_filters.payment == 'all') return 'Payment';
    for (final m in _modes) {
      if (m.$1 == _filters.payment) return m.$2;
    }
    return 'Payment';
  }

  String _accountLabel(ExpenseStore store) {
    if (_filters.account == 'all') return 'All accounts';
    for (final l in store.ledgers()) {
      if (l.id == _filters.account) return l.name;
    }
    return 'All accounts';
  }

  void _update(InsightFilters Function(InsightFilters) change) {
    Haptics.selection();
    setState(() => _filters = change(_filters));
  }

  void _onDate(String value) {
    Haptics.selection();
    if (value == 'custom') {
      _openRangePicker();
      return;
    }
    _update((f) => f.copyWith(clearCustom: true, date: value));
  }

  Future<void> _openRangePicker() async {
    final now = DateTime.now();
    final first = _customFrom ?? DateTime(now.year, now.month, 1);
    final last = _customTo ?? now;
    final result = await showRangePickerDialog(
      context: context,
      initialStart: first,
      initialEnd: last.isBefore(first) ? first : last,
    );
    if (!mounted || result == null) return;
    Haptics.selection();
    setState(() {
      _customFrom = result.start;
      _customTo = result.end;
      _filters = _filters.copyWith(
        date: 'custom',
        customStart: result.start,
        customEnd: result.end,
      );
    });
  }

  Widget _pill({
    required GlobalKey anchorKey,
    required AppColors colors,
    required String label,
    required bool active,
    bool leadingCalendar = false,
    bool alignRight = false,
    required List<HistoryMenuItem> items,
    required String selected,
    required ValueChanged<String> onSelected,
    bool overlay = false,
  }) {
    return HistoryFilterPill(
      key: overlay ? null : anchorKey,
      label: label,
      active: active,
      open: !overlay && _openMenuKey == anchorKey,
      leadingCalendar: leadingCalendar,
      onTap: overlay
          ? null
          : () => _openMenu(
                anchorKey,
                items: items,
                selected: selected,
                alignRight: alignRight,
                onSelected: onSelected,
                anchorOverlay: _pill(
                  anchorKey: anchorKey,
                  colors: colors,
                  label: label,
                  active: active,
                  leadingCalendar: leadingCalendar,
                  alignRight: alignRight,
                  items: items,
                  selected: selected,
                  onSelected: onSelected,
                  overlay: true,
                ),
              ),
    );
  }

  Future<void> _openMenu(
    GlobalKey key, {
    required List<HistoryMenuItem> items,
    required String selected,
    required ValueChanged<String> onSelected,
    required Widget anchorOverlay,
    bool alignRight = false,
  }) async {
    final ctx = key.currentContext;
    if (ctx == null) return;
    if (Scrollable.maybeOf(ctx) != null) {
      final box = ctx.findRenderObject() as RenderBox;
      final rect = box.localToGlobal(Offset.zero) & box.size;
      final screen = MediaQuery.sizeOf(context);
      if (rect.left < Spacing.screen ||
          rect.right > screen.width - Spacing.screen) {
        await Scrollable.ensureVisible(
          ctx,
          alignment: 0.5,
          duration: Motion.of(context, Motion.fast),
          curve: Motion.ease,
        );
      }
    }
    if (!mounted) return;
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    setState(() => _openMenuKey = key);
    final value = await showHistoryMenu(
      context: context,
      anchorRect: rect,
      anchorOverlay: anchorOverlay,
      items: items,
      selected: selected,
      alignRight: alignRight,
    );
    if (!mounted) return;
    setState(() => _openMenuKey = null);
    if (value != null) onSelected(value);
  }

  // ---------------------------------------------------------------- cards

  Widget? _cardFor(
    BuildContext context,
    InsightCard card,
    ExpenseStore store,
    InsightData data,
    AppColors colors,
    bool hidden,
  ) {
    switch (card) {
      case InsightCard.summary:
        if (data.txnCount == 0) {
          return _quiet(
            card,
            data,
            colors,
            'Nothing here yet. Add an entry to see your insights.',
          );
        }
        return _summaryCard(colors, data, hidden);
      case InsightCard.highlights:
        if (data.highlights.isEmpty) return null;
        return _section(
          card,
          data,
          colors,
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final line in data.highlights)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.auto_awesome, size: 18, color: colors.accent),
                        const SizedBox(width: Spacing.sm),
                        Expanded(
                          child: Text(
                            line,
                            style: AppType.body.copyWith(
                              fontSize: 15,
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      case InsightCard.cashFlow:
        if (data.buckets.isEmpty) return _quiet(card, data, colors, 'No cash flow in this period.');
        return _section(
          card,
          data,
          colors,
          AppCard(
            padding: const EdgeInsets.fromLTRB(
              Spacing.lg, Spacing.md, Spacing.lg, Spacing.md,
            ),
            child: _Bars(
              buckets: data.buckets,
              colors: colors,
              hidden: hidden,
              height: 132,
            ),
          ),
        );
      case InsightCard.whereItWent:
        if (data.byCategory.isEmpty) {
          return _quiet(card, data, colors, 'No spending to break down yet.');
        }
        return _section(card, data, colors, _categoryCard(store, data, colors, hidden));
      case InsightCard.trend:
        if (data.buckets.isEmpty) {
          return _quiet(card, data, colors, 'No trend to show yet.');
        }
        return _section(
          card,
          data,
          colors,
          AppCard(
            padding: const EdgeInsets.fromLTRB(
              Spacing.lg, Spacing.md, Spacing.lg, Spacing.md,
            ),
            child: _TrendChart(
              current: data.buckets,
              previous: data.previousBuckets,
              colors: colors,
              hidden: hidden,
            ),
          ),
        );
      case InsightCard.forecast:
        return _section(
          card,
          data,
          colors,
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  data.projected == null
                      ? 'Total spent'
                      : 'Projected total',
                  style: AppType.caption.copyWith(color: colors.textSecondary),
                ),
                const SizedBox(height: Spacing.xs),
                _moneyText(data.projected ?? data.spend, hidden, colors, AppType.statValue.copyWith(fontSize: 24)),
                const SizedBox(height: Spacing.xs),
                Text(
                  'Daily average ${_amount(data.averagePerDay, hidden)}',
                  style: AppType.caption.copyWith(color: colors.textSecondary),
                ),
              ],
            ),
          ),
        );
      case InsightCard.movers:
        if (data.movers.isEmpty) return null;
        return _section(
          card,
          data,
          colors,
          AppCard.group(
            children: [
              for (final m in data.movers)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.lg,
                    vertical: Spacing.md,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        store.categoryOf(m.id).iconData,
                        size: 20,
                        color: Color(m.color),
                      ),
                      const SizedBox(width: Spacing.sm),
                      Expanded(
                        child: Text(
                          m.name,
                          style: AppType.body.copyWith(fontSize: 15),
                        ),
                      ),
                      Text(
                        '${m.change! < 0 ? '↓' : '↑'} '
                        '${(m.change!.abs() * 100).round()}%',
                        style: AppType.amount.copyWith(
                          color: m.change! < 0 ? colors.income : colors.expense,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      case InsightCard.howYouPay:
        if (data.byPayment.isEmpty) {
          return _quiet(card, data, colors, 'No payment methods to show.');
        }
        return _section(
          card,
          data,
          colors,
          _payCard(store, data, colors, hidden),
        );
      case InsightCard.rhythm:
        if (data.rhythmBuckets.isEmpty) {
          return _quiet(card, data, colors, 'No monthly rhythm yet.');
        }
        return _section(
          card,
          data,
          colors,
          _rhythmCard(data, colors, hidden),
        );
      case InsightCard.loans:
        return _loanCard(card, data, colors, store, hidden);
      case InsightCard.largest:
        if (data.topExpenses.isEmpty) {
          return _quiet(card, data, colors, 'No expenses in this period.');
        }
        return _section(
          card,
          data,
          colors,
          AppCard.group(
            children: [
              for (final t in data.topExpenses.take(5))
                _expenseRow(context, colors, store, t, hidden),
            ],
          ),
        );
      default:
        return _optionalCard(card, data, store, colors, hidden);
    }
  }

  Widget _section(
    InsightCard card,
    InsightData data,
    AppColors colors,
    Widget child,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          card.title,
          trailing: Text(
            data.periodLabel,
            style: AppType.caption.copyWith(
              fontSize: 13,
              color: colors.textSecondary,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.headingToCard),
        child,
      ],
    );
  }

  Widget? _quiet(
    InsightCard card,
    InsightData data,
    AppColors colors,
    String message,
  ) =>
      _section(
        card,
        data,
        colors,
        AppCard(
          child: Text(
            message,
            style: AppType.caption.copyWith(color: colors.textSecondary),
          ),
        ),
      );

  Widget _summaryCard(AppColors colors, InsightData data, bool hidden) {
    final showIncome = _filters.type != 'expense';
    return AppCard(
      key: const Key('insights-summary-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Spent · ${data.periodLabel}',
            style: AppType.caption.copyWith(color: colors.textSecondary),
          ),
          const SizedBox(height: Spacing.xs),
          Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: _comparePill(colors),
            ),
          ),
          const SizedBox(height: Spacing.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: hidden
                  ? Text(
                      hiddenMoney(),
                      style: AppType.heroAmount.copyWith(
                        color: colors.expense,
                      ),
                    )
                  : MoneyText(
                      value: data.spend,
                      digitsStyle: AppType.heroAmount.copyWith(
                        color: colors.expense,
                      ),
                      semanticsLabel: money(data.spend),
                    ),
            ),
          ),
          const SizedBox(height: Spacing.xs),
          if (_comparison(colors, data) case final Widget compare?) compare,
          const SizedBox(height: Spacing.lg),
          Divider(height: 1, thickness: 1, color: colors.hairline),
          const SizedBox(height: Spacing.md),
          Row(
            children: [
              if (showIncome)
                _miniStat(colors, 'Income', data.income, colors.income, hidden),
              if (showIncome) _miniDivider(colors),
              _miniStat(
                colors,
                'Net',
                data.net,
                data.net < 0 ? colors.expense : colors.income,
                hidden,
              ),
              if (showIncome && data.income > 0) ...[
                _miniDivider(colors),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        'Saved',
                        style: AppType.caption.copyWith(
                          fontSize: 11,
                          color: colors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${(data.savingRate * 100).round()}%',
                        style: AppType.statValue.copyWith(
                          fontSize: 15,
                          color: colors.income,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _comparePill(AppColors colors) {
    return HistoryFilterPill(
      key: _compareKey,
      label: 'Compare: ${_filters.compare.label}',
      active: _filters.compare != InsightCompare.off,
      onTap: () async {
        final box = _compareKey.currentContext?.findRenderObject() as RenderBox?;
        if (box == null) return;
        final rect = box.localToGlobal(Offset.zero) & box.size;
        Haptics.selection();
        final value = await showHistoryMenu(
          context: context,
          anchorRect: rect,
          alignRight: true,
          anchorOverlay: HistoryFilterPill(
            label: 'Compare: ${_filters.compare.label}',
            active: _filters.compare != InsightCompare.off,
            open: true,
          ),
          selected: _filters.compare.label,
          items: [
            for (final mode in InsightCompare.values)
              HistoryMenuItem(value: mode.label, label: mode.label),
          ],
        );
        if (value != null && mounted) {
          _update((f) => f.copyWith(compare: InsightCompare.fromLabel(value)));
        }
      },
    );
  }

  Widget? _comparison(AppColors colors, InsightData data) {
    final change = data.spendChange;
    if (change == null) return null;
    final pct = change * 100;
    if (pct.abs() < 1) {
      return Text(
        'About the same as ${data.compareLabel}.',
        style: AppType.caption.copyWith(color: colors.textSecondary),
      );
    }
    final less = pct < 0;
    final color = less ? colors.income : colors.expense;
    return Row(
      children: [
        Icon(
          less ? Icons.trending_down : Icons.trending_up,
          size: 16,
          color: color,
        ),
        const SizedBox(width: Spacing.xs),
        Flexible(
          child: Text(
            '${pct.abs().round()}% ${less ? 'less' : 'more'} '
            'than ${data.compareLabel}',
            maxLines: 2,
            style: AppType.caption.copyWith(color: color),
          ),
        ),
      ],
    );
  }

  Widget _miniStat(
    AppColors colors,
    String label,
    double value,
    Color color,
    bool hidden,
  ) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.caption.copyWith(
              fontSize: 11,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              _amount(value, hidden),
              maxLines: 1,
              style: AppType.statValue.copyWith(fontSize: 15, color: color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniDivider(AppColors colors) =>
      Container(width: 1, height: 28, color: colors.hairline);

  Widget _moneyText(
    double value,
    bool hidden,
    AppColors colors,
    TextStyle style,
  ) {
    if (hidden) {
      return Text(hiddenMoney(), style: style);
    }
    return MoneyText(
      value: value,
      digitsStyle: style,
      semanticsLabel: money(value),
    );
  }

  String _amount(double value, bool hidden) =>
      hidden ? hiddenMoney() : money(value);

  // ------------------------------------------------------------ categories

  Widget _categoryCard(
    ExpenseStore store,
    InsightData data,
    AppColors colors,
    bool hidden,
  ) {
    final entries = data.byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final slices = <_Slice>[
      for (final e in entries.take(5))
        _Slice(
          label: store.categoryOf(e.key).name,
          value: e.value,
          color: store.categoryOf(e.key).colorValue,
          id: e.key,
        ),
    ];
    if (entries.length > 5) {
      slices.add(
        _Slice(
          label: '${entries.length - 5} smaller categories',
          value: entries.skip(5).fold<double>(0, (s, e) => s + e.value),
          color: colors.textSecondary.withValues(alpha: 0.45),
          id: '',
        ),
      );
    }
    return AppCard(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final ring = _Ring(
            slices: slices,
            total: data.spend,
            colors: colors,
            hidden: hidden,
          );
          final legend = Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final s in slices)
                _legendRow(s, data.spend, colors, hidden, store),
            ],
          );
          if (constraints.maxWidth < 520) {
            return Column(
              children: [ring, const SizedBox(height: Spacing.lg), legend],
            );
          }
          return Row(
            children: [ring, const SizedBox(width: Spacing.xl), Expanded(child: legend)],
          );
        },
      ),
    );
  }

  Widget _legendRow(
    _Slice slice,
    double total,
    AppColors colors,
    bool hidden,
    ExpenseStore store,
  ) {
    final canOpen = slice.id.isNotEmpty && widget.onOpenCategory != null;
    return Semantics(
      button: canOpen,
      label: canOpen ? 'Show ${slice.label} in History' : null,
      child: InkWell(
        onTap: canOpen
            ? () {
                Haptics.selection();
                widget.onOpenCategory!(slice.id);
              }
            : null,
        borderRadius: BorderRadius.circular(Radii.icon),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: slice.color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  slice.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.body.copyWith(fontSize: 14),
                ),
              ),
              Text(
                _percent(slice.value, total),
                style: AppType.caption.copyWith(
                  fontSize: 12,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(width: Spacing.md),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    _amount(slice.value, hidden),
                    style: AppType.amount.copyWith(fontSize: 14),
                  ),
                ),
              ),
              if (canOpen) ...[
                const SizedBox(width: Spacing.xs),
                Icon(Icons.chevron_right, size: 16, color: colors.textSecondary),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------- how you pay

  static const _payColors = [
    Color(0xFF4E6EA8),
    Color(0xFFB7793D),
    Color(0xFF8C5BA8),
    Color(0xFF4C8A6B),
    Color(0xFF9C5963),
  ];

  Widget _payCard(
    ExpenseStore store,
    InsightData data,
    AppColors colors,
    bool hidden,
  ) {
    final entries = data.byPayment.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return AppCard(
      key: const Key('insights-how-you-pay'),
      padding: const EdgeInsets.fromLTRB(
        Spacing.lg, Spacing.md, Spacing.lg, Spacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 8,
              child: Row(
                children: [
                  for (var i = 0; i < entries.length; i++) ...[
                    if (i > 0) const SizedBox(width: 3),
                    Expanded(
                      flex: math.max(
                        1,
                        (entries[i].value / data.spend * 10000).round(),
                      ),
                      child: ColoredBox(
                        color: _payColors[i % _payColors.length],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: Spacing.md),
          for (var i = 0; i < entries.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _payColors[i % _payColors.length],
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _modeLabel(entries[i].key),
                      style: AppType.body.copyWith(fontSize: 14),
                    ),
                  ),
                  Text(
                    _percent(entries[i].value, data.spend),
                    style: AppType.caption.copyWith(
                      fontSize: 12,
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(width: Spacing.md),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 110),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        _amount(entries[i].value, hidden),
                        style: AppType.amount.copyWith(fontSize: 14),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _modeLabel(String mode) {
    for (final m in _modes) {
      if (m.$1 == mode) return m.$2;
    }
    return 'Other';
  }

  // --------------------------------------------------------------- rhythm

  Widget _rhythmCard(InsightData data, AppColors colors, bool hidden) {
    var highest = data.rhythmBuckets.first;
    for (final b in data.rhythmBuckets) {
      if (b.spend > highest.spend) highest = b;
    }
    return AppCard(
      padding: const EdgeInsets.fromLTRB(
        Spacing.lg, Spacing.md, Spacing.lg, Spacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Average saved per month',
                  style: AppType.caption.copyWith(color: colors.textSecondary),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.sm,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: colors.accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(Radii.pill),
                ),
                child: Text(
                  '${(data.savingRate * 100).round()}% saved',
                  style: AppType.caption.copyWith(
                    fontSize: 11,
                    color: colors.accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: Spacing.xs),
          _moneyText(
            data.averageSavedPerMonth,
            hidden,
            colors,
            AppType.statValue.copyWith(fontSize: 20),
          ),
          const SizedBox(height: Spacing.md),
          _Bars(
            buckets: data.rhythmBuckets,
            colors: colors,
            hidden: hidden,
            height: 108,
          ),
          const SizedBox(height: Spacing.sm),
          Text(
            'Highest spend: ${_amount(highest.spend, hidden)} · '
            '${appTrendMonthShort(highest.start)}',
            style: AppType.caption.copyWith(
              fontSize: 12,
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------- loan

  Widget _loanCard(
    InsightCard card,
    InsightData data,
    AppColors colors,
    ExpenseStore store,
    bool hidden,
  ) {
    final receive = _loanTotal(store, borrowed: false, account: _filters.account);
    final return_ = _loanTotal(store, borrowed: true, account: _filters.account);
    final settled = receive == 0 && return_ == 0;
    final content = AppCard(
      onTap: widget.onOpenLent,
      child: settled
          ? Row(
              children: [
                Expanded(
                  child: Text(
                    'All settled. Nothing to receive or return.',
                    style: AppType.body.copyWith(
                      fontSize: 14,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                Icon(Icons.chevron_right, size: 18, color: colors.textSecondary),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _loanRow('To receive', receive, hidden, colors),
                const SizedBox(height: Spacing.md),
                _loanRow('To return', return_, hidden, colors),
              ],
            ),
    );
    return _section(card, data, colors, content);
  }

  double _loanTotal(ExpenseStore store, {required bool borrowed, required String account}) {
    var sum = 0.0;
    for (final loan in store.ledgerLoans) {
      if (account != 'all' && loan.ledgerId != account) continue;
      if (loan.settled || loan.isBorrowed != borrowed) continue;
      sum += loan.pending;
    }
    return sum;
  }

  Widget _loanRow(String label, double value, bool hidden, AppColors colors) =>
      Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: AppType.body.copyWith(
                fontSize: DesignTokens.insightsLoanLabelSize,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Text(
            _amount(value, hidden),
            style: AppType.statValue.copyWith(
              fontSize: DesignTokens.insightsLoanValueSize,
            ),
          ),
        ],
      );

  Widget _expenseRow(
    BuildContext context,
    AppColors colors,
    ExpenseStore store,
    Txn txn,
    bool hidden,
  ) {
    final category = store.categoryOf(txn.categoryId);
    return AppListRow(
      key: Key('insights-expense-${txn.id}'),
      category: category,
      title: txn.note.isEmpty ? category.name : txn.note,
      subtitle: '${dayStr(txn.dateTime)} · ${category.name}',
      amount: _amount(txn.amount, hidden),
      amountColor: colors.expense,
      onTap: () => showEntryActions(context, store, txn),
    );
  }

  // -------------------------------------------------------------- optional

  Widget? _optionalCard(
    InsightCard card,
    InsightData data,
    ExpenseStore store,
    AppColors colors,
    bool hidden,
  ) {
    switch (card) {
      case InsightCard.topNotes:
        final notes = data.byNote.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        if (notes.isEmpty) return null;
        return _section(card, data, colors, _rows(notes.take(5).map(
          (e) => (e.key, _amount(e.value, hidden)),
        )));
      case InsightCard.incomeSources:
        final sources = data.byIncomeSource.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        if (sources.isEmpty) return null;
        return _section(card, data, colors, _rows(sources.take(5).map(
          (e) => (e.key, _amount(e.value, hidden)),
        )));
      case InsightCard.personalBusiness:
        if (_filters.account != 'all' || data.byLedger.isEmpty) return null;
        final names = <String, String>{
          for (final l in store.ledgers()) l.id: l.name,
        };
        return _section(
          card,
          data,
          colors,
          _rows(
            data.byLedger.entries.map(
              (e) => (names[e.key] ?? e.key, _amount(e.value, hidden)),
            ),
          ),
        );
      case InsightCard.weekday:
        if (data.expenseCount == 0) return null;
        final labels = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
        final max = data.byWeekday.fold<double>(
          1,
          (m, v) => math.max(m, v),
        );
        return _section(
          card,
          data,
          colors,
          AppCard(
            child: SizedBox(
              height: 120,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Container(
                              width: double.infinity,
                              height: math.max(
                                2,
                                data.byWeekday[i] / max * 80,
                              ),
                              decoration: BoxDecoration(
                                color: colors.accent,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(3),
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              labels[i],
                              style: AppType.caption.copyWith(fontSize: 10),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      case InsightCard.noSpend:
        return _section(
          card,
          data,
          colors,
          AppCard(
            child: Text(
              '${data.totalDays - data.spendDays} no-spend days · '
              'longest streak ${data.longestNoSpendStreak} days',
              style: AppType.body.copyWith(fontSize: 15),
            ),
          ),
        );
      case InsightCard.recurring:
        final notes = data.byNote.entries.where((e) => e.value > 0).toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        if (notes.isEmpty) return null;
        return _section(
          card,
          data,
          colors,
          _rows(notes.take(5).map(
            (e) => (e.key, _amount(e.value, hidden)),
          )),
        );
      case InsightCard.biggestDay:
        final big = data.biggestDay;
        if (big == null) return null;
        return _section(
          card,
          data,
          colors,
          AppCard(
            child: Text(
              '${dayStr(big.day)} · ${_amount(big.amount, hidden)}',
              style: AppType.body.copyWith(fontSize: 15),
            ),
          ),
        );
      case InsightCard.loanAgeing:
        final loans = store.ledgerLoans.where((l) => !l.settled).toList()
          ..sort((a, b) => a.dateLent.compareTo(b.dateLent));
        if (loans.isEmpty) return null;
        final oldest = loans.first;
        return _section(
          card,
          data,
          colors,
          AppCard(
            child: Text(
              '${oldest.person} · ${dayStr(DateTime.fromMillisecondsSinceEpoch(oldest.dateLent))}',
              style: AppType.body.copyWith(fontSize: 15),
            ),
          ),
        );
      case InsightCard.events:
        if (data.byEvent.isEmpty) return null;
        final names = <String, String>{
          for (final p in store.projects) p.id: p.name,
        };
        return _section(
          card,
          data,
          colors,
          _rows(
            data.byEvent.entries.map(
              (e) => (names[e.key] ?? e.key, _amount(e.value, hidden)),
            ),
          ),
        );
      default:
        return null;
    }
  }

  Widget _rows(Iterable<(String, String)> rows) => AppCard.group(
    children: [
      for (final row in rows)
        Padding(
          padding: const EdgeInsets.all(Spacing.lg),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  row.$1,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.body.copyWith(fontSize: 15),
                ),
              ),
              const SizedBox(width: Spacing.sm),
              Text(row.$2, style: AppType.amount.copyWith(fontSize: 14)),
            ],
          ),
        ),
    ],
  );

  // -------------------------------------------------------------- customize

  Widget _customizeRow(AppColors colors) {
    return AppCard(
      onTap: () {
        Haptics.selection();
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const EditInsightsScreen(),
          ),
        );
      },
      child: Row(
        children: [
          Icon(Icons.tune, size: 20, color: colors.textSecondary),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: Text(
              'Customize insights',
              style: AppType.body.copyWith(fontSize: 15),
            ),
          ),
          Icon(Icons.chevron_right, size: 18, color: colors.textSecondary),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- export

  Widget _shareButton(
    BuildContext context,
    ExpenseStore store,
    InsightData data,
    AppColors colors,
  ) {
    return AppPopupMenu(
      tooltip: 'Share report',
      icon: Icons.ios_share,
      buttonBuilder: (context, open, toggle) {
        return Container(
          width: DesignTokens.homeAvatar,
          height: DesignTokens.homeAvatar,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: open ? colors.selectedFill : colors.surface2,
            border: Border.all(color: colors.cardBorder),
          ),
          child: IconButton(
            key: const Key('insights-share-button'),
            tooltip: 'Share report',
            onPressed: toggle,
            padding: EdgeInsets.zero,
            icon: Icon(
              Icons.ios_share,
              size: 20,
              color: open ? colors.accent : colors.textPrimary,
            ),
          ),
        );
      },
      items: [
        PopupItem(
          icon: Icons.image_outlined,
          label: 'Share as image',
          onTap: () => _export(context, store, data, pdf: false),
        ),
        PopupItem(
          icon: Icons.picture_as_pdf_outlined,
          label: 'Save as PDF',
          onTap: () => _export(context, store, data, pdf: true),
        ),
        PopupItem(
          icon: Icons.checklist_outlined,
          label: 'Choose sections',
          dividerBefore: true,
          onTap: () => _chooseSections(context, store),
        ),
      ],
    );
  }

  List<InsightCard> _reportSections(ExpenseStore store) {
    final wanted = store.insightReportSections.toSet();
    return InsightCard.values
        .where((c) => c != InsightCard.summary && wanted.contains(c.id))
        .toList();
  }

  InsightReportInfo _reportInfo(ExpenseStore store, InsightData data) {
    return InsightReportInfo(
      data: data,
      hidden: store.hideBalance,
      accountLabel: _accountLabel(store),
      toReceive: _loanTotal(store, borrowed: false, account: _filters.account),
      toReturn: _loanTotal(store, borrowed: true, account: _filters.account),
      accent: Theme.of(context).extension<AppColors>()?.accent ??
          DesignTokens.lightAccent,
      generatedAt: DateTime.now(),
    );
  }

  Future<void> _export(
    BuildContext context,
    ExpenseStore store,
    InsightData data, {
    required bool pdf,
  }) async {
    final info = _reportInfo(store, data);
    final sections = _reportSections(store);
    _busy(true);
    try {
      if (pdf) {
        await InsightExporter.sharePdf(context, info: info, sections: sections);
      } else {
        await InsightExporter.shareImage(context, info: info, sections: sections);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not create the report.')),
        );
      }
    } finally {
      _busy(false);
    }
  }

  void _busy(bool active) {
    if (!mounted) return;
    if (active) {
      if (_busyEntry != null) return;
      final entry = OverlayEntry(
        builder: (_) => Positioned(
          top: MediaQuery.sizeOf(context).height * 0.12,
          right: Spacing.screen,
          child: Material(
            color: Colors.transparent,
            child: Container(
              padding: const EdgeInsets.all(Spacing.sm),
              decoration: BoxDecoration(
                color: AppColors.of(context).surface2,
                borderRadius: Radii.cardRadius,
                border: Border.all(color: AppColors.of(context).cardBorder),
              ),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.of(context).accent,
                ),
              ),
            ),
          ),
        ),
      );
      Overlay.of(context).insert(entry);
      _busyEntry = entry;
    } else {
      _busyEntry?.remove();
      _busyEntry = null;
    }
  }

  Future<void> _chooseSections(BuildContext context, ExpenseStore store) async {
    Haptics.selection();
    final selected = store.insightReportSections.toSet();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
        child: Container(
          margin: const EdgeInsets.all(Spacing.screen),
          decoration: BoxDecoration(
            color: AppColors.of(ctx).card,
            borderRadius: Radii.cardLargeRadius,
            border: Border.all(color: AppColors.of(ctx).cardBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: Spacing.md),
              Text(
                'Choose sections',
                style: AppType.title.copyWith(
                  fontSize: 18,
                  color: AppColors.of(ctx).textPrimary,
                ),
              ),
              const SizedBox(height: Spacing.sm),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final card in InsightCard.values)
                        if (card != InsightCard.summary)
                          PopupMenuRow(
                            itemKey: Key('report-section-${card.id}'),
                            label: card.title,
                            reserveIconSlot: false,
                            trailing: IgnorePointer(
                              child: Switch(
                                value: selected.contains(card.id),
                                onChanged: (_) {},
                              ),
                            ),
                            onTap: () => setSheetState(() {
                              if (selected.contains(card.id)) {
                                selected.remove(card.id);
                              } else {
                                selected.add(card.id);
                              }
                            }),
                          ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: Spacing.sm),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
                child: FilledButton(
                  onPressed: () {
                    store.setInsightReportSections(selected.toList());
                    Navigator.of(ctx).pop();
                  },
                  child: const Text('Done'),
                ),
              ),
              const SizedBox(height: Spacing.md),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

// ---------------------------------------------------------------- widgets

class _Slice {
  const _Slice({
    required this.label,
    required this.id,
    required this.value,
    required this.color,
  });

  final String label;
  final String id;
  final double value;
  final Color color;
}

class _Ring extends StatelessWidget {
  const _Ring({
    required this.slices,
    required this.total,
    required this.colors,
    required this.hidden,
  });

  final List<_Slice> slices;
  final double total;
  final AppColors colors;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 168,
      height: 168,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _RingPainter(slices: slices, track: colors.track),
            ),
          ),
          SizedBox(
            width: 106,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    hidden ? hiddenMoney() : money(total),
                    maxLines: 1,
                    style: AppType.statValue.copyWith(fontSize: 20),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'spent',
                  style: AppType.caption.copyWith(
                    fontSize: 11,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.slices, required this.track});

  final List<_Slice> slices;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const thickness = 14.0;
    final radius = math.min(size.width, size.height) / 2 - thickness / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = thickness,
    );
    final total = slices.fold<double>(0, (s, slice) => s + slice.value);
    if (total <= 0) return;
    var start = -math.pi / 2;
    for (final slice in slices) {
      final sweep = slice.value / total * math.pi * 2;
      if (sweep > 0.02) {
        canvas.drawArc(
          rect,
          start + 0.01,
          sweep - 0.02,
          false,
          Paint()
            ..color = slice.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = thickness,
        );
      }
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.track != track || old.slices != slices;
}

class _Bars extends StatelessWidget {
  const _Bars({
    required this.buckets,
    required this.colors,
    required this.hidden,
    required this.height,
  });

  final List<InsightBucket> buckets;
  final AppColors colors;
  final bool hidden;
  final double height;

  @override
  Widget build(BuildContext context) {
    final max = buckets.fold<double>(
      1,
      (m, b) => math.max(m, math.max(b.spend, b.income)),
    );
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final b in buckets)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(
                  children: [
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) => Align(
                          alignment: Alignment.bottomCenter,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Container(
                                width: 9,
                                height: math.max(
                                  2,
                                  b.spend / max * constraints.maxHeight,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.expense,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(3),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 3),
                              Container(
                                width: 9,
                                height: math.max(
                                  2,
                                  b.income / max * constraints.maxHeight,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.income,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(3),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _label(b),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.caption.copyWith(
                        fontSize: 10,
                        color: colors.textSecondary,
                      ),
                    ),
                    if (!hidden)
                      Text(
                        money(b.spend),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.caption.copyWith(
                          fontSize: 9,
                          color: colors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _label(InsightBucket b) {
    final d = b.start;
    if (d.day == 1) return appTrendMonthShort(d);
    return '${d.day}';
  }
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({
    required this.current,
    required this.previous,
    required this.colors,
    required this.hidden,
  });

  final List<InsightBucket> current;
  final List<InsightBucket> previous;
  final AppColors colors;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 140,
      child: CustomPaint(
        painter: _LinePainter(
          current: current.map((b) => b.spend).toList(),
          previous: previous.map((b) => b.spend).toList(),
          expense: colors.expense,
          muted: colors.textSecondary,
          showAxis: !hidden,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  const _LinePainter({
    required this.current,
    required this.previous,
    required this.expense,
    required this.muted,
    required this.showAxis,
  });

  final List<double> current;
  final List<double> previous;
  final Color expense;
  final Color muted;
  final bool showAxis;

  @override
  void paint(Canvas canvas, Size size) {
    if (current.isEmpty) return;
    final max = math.max(
      1.0,
      current.fold<double>(0, (m, v) => math.max(m, v)),
    );
    List<Offset> points(List<double> values) => [
      for (var i = 0; i < values.length; i++)
        Offset(
          size.width * (values.length == 1 ? 0.5 : i / (values.length - 1)),
          size.height - 26 - values[i] / max * (size.height - 46),
        ),
    ];
    if (previous.isNotEmpty) {
      final path = Path()..addPolygon(points(previous), false);
      final dashed = Path();
      for (final metric in path.computeMetrics()) {
        var d = 0.0;
        while (d < metric.length) {
          final end = d + 7;
          dashed.addPath(
            metric.extractPath(d, math.min(end, metric.length)),
            Offset.zero,
          );
          d = end + 6;
        }
      }
      canvas.drawPath(
        dashed,
        Paint()
          ..color = muted.withValues(alpha: 0.4)
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke,
      );
    }
    canvas.drawPath(
      Path()..addPolygon(points(current), false),
      Paint()
        ..color = expense
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke,
    );
    if (showAxis) {
      final p = TextPainter(
        text: TextSpan(
          text: money(0),
          style: AppType.caption.copyWith(fontSize: 10, color: muted),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      p.paint(canvas, Offset(0, size.height - p.height));
    }
  }

  @override
  bool shouldRepaint(covariant _LinePainter old) =>
      old.current != current || old.previous != previous || old.showAxis != showAxis;
}

String _percent(double value, double total) {
  if (total <= 0) return '0%';
  final pct = value / total * 100;
  if (pct > 0 && pct < 1) return '<1%';
  return '${pct.round()}%';
}

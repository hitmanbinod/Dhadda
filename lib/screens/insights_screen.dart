import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_dates.dart';
import '../format.dart';
import '../insight_data.dart';
import '../insight_layout.dart';
import '../screens/edit_insights_screen.dart';
import '../store.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/top_bar_tokens.dart';
import '../theme/typography.dart';
import '../widgets/app_chip.dart';
import '../widgets/app_screen.dart';
import '../widgets/collapsing_top_bar.dart';
import '../widgets/entry_actions.dart';
import '../widgets/history_filter_bar.dart';
import '../widgets/insight_export.dart';
import '../widgets/insight_report.dart';
import '../widgets/page.dart' show kPageMaxWidth;
import '../widgets/menu_icons.dart';
import '../widgets/popup_menu.dart';
import '../widgets/range_picker_dialog.dart';
import '../widgets/section_header.dart';

/// One vertical rhythm for the whole page: 20 gutters, 12 title→card,
/// 32 card→next title, 12/16 inside cards, 24 under the pinned pill row.
/// The pinned-header sliver already reserves 8dp below the pills, so the
/// explicit spacer is 16dp to give a true 24dp visual gap.
abstract final class _Metrics {
  static const double side = 20;
  static const double cardPad = 20;
  static const double inside = 12;
  static const double insideWide = 16;
  static const double headingToCard = 12;
  static const double sectionGap = 32;
  static const double pillToContent = 16;
  static const double bottomExtra = 24;
  static const double pillRowHeight = 42;
  static const double display = 38;
  static const double body = 15;
  static const double bodySmall = 14;
  static const double caption = 13;
  static const double captionSmall = 12;
  static const double cardRadius = 20;
  static const double tapScale = 0.97;
  static const Duration cardMotion = Duration(milliseconds: 200);
  static const Duration chartMotion = Duration(milliseconds: 400);
  static const Duration numberMotion = Duration(milliseconds: 150);
  static const Duration stagger = Duration(milliseconds: 30);
}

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

  /// "See all" on Largest expenses: History with the active filters, sorted
  /// by amount. The shell owns navigation.
  final ValueChanged<InsightData>? onOpenLargest;

  const InsightsScreen({
    super.key,
    this.onOpenSettings,
    this.onOpenLent,
    this.onOpenAccount,
    this.onOpenCategory,
    this.onOpenLargest,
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
    final key =
        '${store.updatedAt}|${store.calendarSystem}|'
        '${now.year}-${now.month}-${now.day}|${_filters.key}|'
        '${_filters.compare.index}';
    if (_cached != null && key == _cacheKey) return _cached!;
    final data = computeInsightData(
      txns: store.transactions,
      filters: _filters,
      now: now,
      categories: store.categories,
      ledgers: store.ledgers(),
      ledgerOf: (t) => t.ledgerId.isEmpty ? store.currentLedgerId : t.ledgerId,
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
        var cardIndex = 0;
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
          if (cards.isNotEmpty) {
            cards.add(const SizedBox(height: _Metrics.sectionGap));
          }
          cards.add(_CardEntrance(index: cardIndex++, child: widget));
        }

        return AppScreen(
          controller: _scrollCtrl,
          titleScaleAtCollapsed: 18 / TopBarTokens.titleFontSize,
          title: const TopBarTitle('Insights'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _shareButton(context, store, data, colors),
              const SizedBox(width: Spacing.sm),
              _InsightAvatarButton(
                name: store.userName,
                onTap: widget.onOpenSettings,
                tapSize: TopBarTokens.trailingLayoutTapTarget,
              ),
            ],
          ),
          slivers: [
            SliverPersistentHeader(
              pinned: true,
              floating: true,
              delegate: _PinnedPillsDelegate(
                height: _Metrics.pillRowHeight,
                child: ColoredBox(
                  key: const Key('insights-pill-row'),
                  color: colors.background,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: _Metrics.side,
                    ),
                    child: _pillRow(colors, store),
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: _Metrics.pillToContent),
                    ...cards,
                    const SizedBox(height: _Metrics.sectionGap),
                    _CardEntrance(
                      index: cardIndex,
                      child: _customizeRow(colors),
                    ),
                    const SizedBox(height: _Metrics.bottomExtra),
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
    return Theme(
      data: Theme.of(context).copyWith(splashFactory: NoSplash.splashFactory),
      child: SingleChildScrollView(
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
                  HistoryMenuItem(value: l.id, label: l.name, icon: l.iconData),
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
                _ => 'All types',
              },
              active: _filters.type != 'all',
              items: const [
                HistoryMenuItem(
                  value: 'all',
                  label: 'All types',
                  icon: menuReceiptIcon,
                ),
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
    return _SoftTap(
      child: HistoryFilterPill(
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
          return _Card(
            child: Text(
              'Nothing here yet. Add an entry to see your insights.',
              style: AppType.body.copyWith(
                fontSize: _Metrics.bodySmall,
                color: colors.textSecondary,
              ),
            ),
          );
        }
        return _summaryCard(colors, data, hidden);
      case InsightCard.cashFlow:
        if (data.buckets.isEmpty) return null;
        return _section(
          card,
          colors,
          _Card(
            child: _ChartEntrance(
              child: _Bars(
                buckets: data.buckets,
                colors: colors,
                hidden: hidden,
                height: 160,
              ),
            ),
          ),
        );
      case InsightCard.whereItWent:
        if (data.byCategory.isEmpty) return null;
        return _section(
          card,
          colors,
          _categoryCard(store, data, colors, hidden),
        );
      case InsightCard.trend:
        if (data.spendDays < 5) return null;
        final forecast = _filters.date == 'month' && data.projected != null;
        return _section(
          card,
          colors,
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _ChartEntrance(
                  child: _TrendChart(
                    data: data,
                    colors: colors,
                    hidden: hidden,
                    forecast: forecast,
                    compare:
                        _filters.compare != InsightCompare.off &&
                        data.previousTrend.isNotEmpty &&
                        data.previousSpend > 0,
                  ),
                ),
                const SizedBox(height: _Metrics.inside),
                Text(
                  'Cumulative spend, ${data.periodLabel}',
                  style: AppType.caption.copyWith(
                    fontSize: _Metrics.captionSmall,
                    color: colors.textSecondary,
                  ),
                ),
                if (forecast) ...[
                  const SizedBox(height: _Metrics.inside),
                  _crossfade(
                    Text(
                      'On pace for ${_amount(data.projected!, hidden)} by month end',
                      style: AppType.caption.copyWith(
                        fontSize: _Metrics.captionSmall,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      case InsightCard.movers:
        if (_filters.compare == InsightCompare.off ||
            data.previousSpend <= 0 ||
            data.movers.isEmpty) {
          return null;
        }
        return _section(
          card,
          colors,
          _Card.group(
            children: [
              for (final m in data.movers.take(3))
                Row(
                  children: [
                    Icon(
                      store.categoryOf(m.id).iconData,
                      size: 20,
                      color: Color(m.color),
                    ),
                    const SizedBox(width: _Metrics.inside),
                    Expanded(
                      child: Text(
                        m.name,
                        style: AppType.body.copyWith(
                          fontSize: _Metrics.bodySmall,
                        ),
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
            ],
          ),
        );
      case InsightCard.howYouPay:
        if (data.byPayment.isEmpty) return null;
        return _section(card, colors, _payCard(store, data, colors, hidden));
      case InsightCard.rhythm:
        if (data.rhythmBuckets.isEmpty) return null;
        return _section(
          card,
          colors,
          _rhythmCard(data, colors, hidden),
          trailing: Text(
            '6 months',
            style: AppType.caption.copyWith(
              fontSize: _Metrics.captionSmall,
              color: colors.textSecondary,
            ),
          ),
        );
      case InsightCard.loans:
        if (store.loans.isEmpty) return null;
        return _loanCard(card, colors, store, hidden);
      case InsightCard.largest:
        if (data.topExpenses.isEmpty) return null;
        return _section(
          card,
          colors,
          _Card.group(
            dividerIndent: 36 + _Metrics.inside,
            children: [
              for (final t in data.topExpenses.take(5))
                _expenseRow(context, colors, store, t, hidden),
            ],
          ),
          trailing: widget.onOpenLargest == null
              ? null
              : _SectionAction(
                  label: 'See all',
                  onTap: () {
                    Haptics.selection();
                    widget.onOpenLargest!(data);
                  },
                ),
        );
      default:
        return _optionalCard(card, data, store, colors, hidden);
    }
  }

  Widget _section(
    InsightCard card,
    AppColors colors,
    Widget child, {
    Widget? trailing,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(card.title, trailing: trailing),
        const SizedBox(height: _Metrics.headingToCard),
        child,
      ],
    );
  }

  Widget _summaryCard(AppColors colors, InsightData data, bool hidden) {
    final displayStyle = AppType.heroAmount.copyWith(
      fontSize: _Metrics.display,
      fontWeight: FontWeight.w600,
      letterSpacing: -1.2,
      color: colors.textPrimary,
    );
    final delta = _comparison(colors, data);
    final highlight = data.heroHighlight;
    return _Card(
      key: const Key('insights-summary-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Spent in ${data.periodLabel}',
                  style: AppType.caption.copyWith(
                    fontSize: _Metrics.caption,
                    color: colors.textSecondary,
                  ),
                ),
              ),
              _comparePill(colors),
            ],
          ),
          const SizedBox(height: _Metrics.inside),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: _crossfade(
              hidden
                  ? Text(hiddenMoney(), style: displayStyle)
                  : _InsightMoney(data.spend, displayStyle),
            ),
          ),
          if (delta != null) ...[
            const SizedBox(height: _Metrics.inside),
            _crossfade(delta),
          ],
          if (highlight != null) ...[
            const SizedBox(height: _Metrics.inside),
            _crossfade(
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.auto_awesome,
                    size: 14,
                    color: colors.textSecondary,
                  ),
                  const SizedBox(width: _Metrics.inside),
                  Expanded(
                    child: Text(
                      highlight,
                      style: AppType.caption.copyWith(
                        fontSize: _Metrics.captionSmall,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: _Metrics.insideWide),
          Divider(height: 1, thickness: 1, color: colors.hairline),
          const SizedBox(height: _Metrics.insideWide),
          Row(
            children: [
              _miniStat(
                colors,
                'Income',
                data.income <= 0 ? null : data.income,
                colors.income,
                hidden,
              ),
              _miniStat(
                colors,
                'Net',
                data.net,
                data.net < 0 ? colors.expense : colors.income,
                hidden,
              ),
              _miniStat(
                colors,
                'Per day',
                data.perDay,
                colors.textPrimary,
                hidden,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _comparePill(AppColors colors) {
    final active = _filters.compare != InsightCompare.off;
    return Theme(
      data: Theme.of(context).copyWith(splashFactory: NoSplash.splashFactory),
      child: _SoftTap(
        child: _compareChip(
          key: _compareKey,
          colors: colors,
          active: active,
          onTap: () async {
            final box =
                _compareKey.currentContext?.findRenderObject() as RenderBox?;
            if (box == null) return;
            final rect = box.localToGlobal(Offset.zero) & box.size;
            Haptics.selection();
            final value = await showHistoryMenu(
              context: context,
              anchorRect: rect,
              alignRight: true,
              anchorOverlay: _compareChip(
                colors: colors,
                active: active,
                onTap: null,
              ),
              selected: _filters.compare.label,
              items: [
                for (final mode in InsightCompare.values)
                  HistoryMenuItem(value: mode.label, label: mode.label),
              ],
            );
            if (value != null && mounted) {
              _update(
                (f) => f.copyWith(compare: InsightCompare.fromLabel(value)),
              );
            }
          },
        ),
      ),
    );
  }

  Widget _compareChip({
    Key? key,
    required AppColors colors,
    required bool active,
    required VoidCallback? onTap,
  }) {
    const radius = Radius.circular(13);
    return SizedBox(
      key: key,
      height: 26,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: const BorderRadius.all(radius),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: active ? colors.selectedFill : colors.surface2,
              borderRadius: const BorderRadius.all(radius),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.compare_arrows,
                  size: 13,
                  color: active ? colors.accent : colors.textSecondary,
                ),
                const SizedBox(width: 4),
                Text(
                  'Compare',
                  style: AppType.caption.copyWith(
                    fontSize: _Metrics.captionSmall,
                    fontWeight: FontWeight.w600,
                    color: active ? colors.accent : colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget? _comparison(AppColors colors, InsightData data) {
    final change = data.spendChange;
    if (change == null || data.previousSpend <= 0) return null;
    final pct = (change * 100).round();
    final color = pct == 0
        ? colors.textSecondary
        : (pct < 0 ? colors.income : colors.expense);
    final copy = pct == 0
        ? 'No change vs ${data.compareLabel}'
        : '${pct.abs()}% ${pct < 0 ? 'less' : 'more'} than ${data.compareLabel}';
    return Text(
      copy,
      maxLines: 2,
      style: AppType.caption.copyWith(fontSize: _Metrics.caption, color: color),
    );
  }

  Widget _miniStat(
    AppColors colors,
    String label,
    double? value,
    Color color,
    bool hidden,
  ) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.caption.copyWith(
              fontSize: _Metrics.captionSmall,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: _Metrics.inside),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: value == null
                ? Text(
                    '—',
                    style: AppType.statValue.copyWith(
                      fontSize: _Metrics.body,
                      color: colors.textSecondary,
                    ),
                  )
                : _crossfade(
                    hidden
                        ? Text(
                            hiddenMoney(),
                            style: AppType.statValue.copyWith(
                              fontSize: _Metrics.body,
                              fontWeight: FontWeight.w600,
                              color: color,
                            ),
                          )
                        : _InsightMoney(
                            value,
                            AppType.statValue.copyWith(
                              fontSize: _Metrics.body,
                              fontWeight: FontWeight.w600,
                              color: color,
                            ),
                          ),
                  ),
          ),
        ],
      ),
    );
  }

  /// Filter changes cross-fade only the numbers; cards and charts stay put.
  Widget _crossfade(Widget child) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return AnimatedSwitcher(
      duration: reduceMotion ? Duration.zero : _Metrics.numberMotion,
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: KeyedSubtree(key: ValueKey(_filters.key), child: child),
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
      for (final e in entries)
        _Slice(
          label: store.categoryOf(e.key).name,
          value: e.value,
          color: _calmColor(store.categoryOf(e.key).colorValue, colors),
          id: e.key,
        ),
    ];
    final top = slices.first;
    return _Card(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final ring = _ChartEntrance(
            child: _Ring(
              slices: slices,
              colors: colors,
              topName: top.label,
              topPercent: _percent(top.value, data.spend),
            ),
          );
          final legend = Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final s in slices.take(5))
                _legendRow(s, data.spend, colors, hidden),
            ],
          );
          if (constraints.maxWidth < 520) {
            return Column(
              children: [
                ring,
                const SizedBox(height: _Metrics.insideWide),
                legend,
              ],
            );
          }
          return Row(
            children: [
              ring,
              const SizedBox(width: _Metrics.sectionGap),
              Expanded(child: legend),
            ],
          );
        },
      ),
    );
  }

  Widget _legendRow(_Slice slice, double total, AppColors colors, bool hidden) {
    final canOpen = slice.id.isNotEmpty && widget.onOpenCategory != null;
    return Theme(
      data: Theme.of(context).copyWith(splashFactory: NoSplash.splashFactory),
      child: _SoftTap(
        child: Semantics(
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
                    const SizedBox(width: _Metrics.inside),
                    Icon(
                      Icons.chevron_right,
                      size: 16,
                      color: colors.textSecondary,
                    ),
                  ],
                ],
              ),
            ),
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
    Color tone(int i) => _calmColor(_payColors[i % _payColors.length], colors);
    return _Card(
      key: const Key('insights-how-you-pay'),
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
                      child: ColoredBox(color: tone(i)),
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
    final average = data.averageSavedPerMonth;
    final numberStyle = AppType.statValue.copyWith(
      fontSize: 24,
      fontWeight: FontWeight.w600,
      color: average < 0 ? colors.expense : colors.income,
    );
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Average net',
            style: AppType.caption.copyWith(
              fontSize: _Metrics.caption,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: _Metrics.inside),
          _crossfade(
            RichText(
              text: TextSpan(
                children: [
                  TextSpan(
                    text: hidden
                        ? hiddenMoney()
                        : '${displaySymbol()} ${moneyNumber(average)}',
                    style: numberStyle,
                  ),
                  TextSpan(
                    text: ' / month',
                    style: AppType.caption.copyWith(
                      fontSize: _Metrics.caption,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: _Metrics.insideWide),
          _ChartEntrance(
            child: _Bars(
              buckets: data.rhythmBuckets,
              colors: colors,
              hidden: hidden,
              height: 136,
            ),
          ),
          const SizedBox(height: _Metrics.inside),
          _CaptionIfItFits(
            text: 'Highest spend: ${_amount(highest.spend, hidden)} · '
                '${appTrendMonthShort(highest.start)}',
            style: AppType.caption.copyWith(
              fontSize: _Metrics.captionSmall,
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
    AppColors colors,
    ExpenseStore store,
    bool hidden,
  ) {
    final receive = _loanTotal(
      store,
      borrowed: false,
      account: _filters.account,
    );
    final return_ = _loanTotal(
      store,
      borrowed: true,
      account: _filters.account,
    );
    final settled = receive == 0 && return_ == 0;
    final content = _Card(
      onTap: widget.onOpenLent,
      child: settled
          ? Row(
              children: [
                Expanded(
                  child: Text(
                    'All settled. Nothing to receive or return.',
                    style: AppType.body.copyWith(
                      fontSize: _Metrics.bodySmall,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: _Metrics.inside),
                Icon(
                  Icons.chevron_right,
                  size: 18,
                  color: colors.textSecondary,
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _loanRow('To receive', receive, hidden, colors),
                const SizedBox(height: _Metrics.inside),
                _loanRow('To return', return_, hidden, colors),
              ],
            ),
    );
    return _section(card, colors, content);
  }

  double _loanTotal(
    ExpenseStore store, {
    required bool borrowed,
    required String account,
  }) {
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
    return Theme(
      data: Theme.of(context).copyWith(splashFactory: NoSplash.splashFactory),
      child: _SoftTap(
        child: InkWell(
          key: Key('insights-expense-${txn.id}'),
          onTap: () => showEntryActions(context, store, txn),
          child: Padding(
            padding: EdgeInsets.zero,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: colors.surface2,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Center(
                    child: Icon(
                      category.iconData,
                      size: 18,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: _Metrics.inside),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        txn.note.trim().isEmpty ? category.name : txn.note,
                        maxLines: 2,
                        style: AppType.body.copyWith(
                          fontSize: _Metrics.bodySmall,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: _Metrics.inside),
                      Text(
                        '${dayStr(txn.dateTime)} · ${category.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.caption.copyWith(
                          fontSize: _Metrics.captionSmall,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: _Metrics.inside),
                _crossfade(
                  Text(
                    _amount(txn.amount, hidden),
                    style: AppType.amount.copyWith(
                      fontSize: _Metrics.bodySmall,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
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
        return _section(
          card,
          colors,
          _rows(notes.take(5).map((e) => (e.key, _amount(e.value, hidden)))),
        );
      case InsightCard.incomeSources:
        final sources = data.byIncomeSource.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        if (sources.isEmpty) return null;
        return _section(
          card,
          colors,
          _rows(sources.take(5).map((e) => (e.key, _amount(e.value, hidden)))),
        );
      case InsightCard.personalBusiness:
        if (_filters.account != 'all' || data.byLedger.isEmpty) return null;
        final names = <String, String>{
          for (final l in store.ledgers()) l.id: l.name,
        };
        return _section(
          card,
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
        final max = data.byWeekday.fold<double>(1, (m, v) => math.max(m, v));
        return _section(
          card,
          colors,
          _Card(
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
                              height: math.max(2, data.byWeekday[i] / max * 80),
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
          colors,
          _Card(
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
          colors,
          _rows(notes.take(5).map((e) => (e.key, _amount(e.value, hidden)))),
        );
      case InsightCard.biggestDay:
        final big = data.biggestDay;
        if (big == null) return null;
        return _section(
          card,
          colors,
          _Card(
            child: Text(
              '${dayStr(big.day)} · ${_amount(big.amount, hidden)}',
              style: AppType.body.copyWith(fontSize: 15),
            ),
          ),
        );
      case InsightCard.loanAgeing:
        final line = _oldestOpenLoanLine(store);
        if (line == null) return null;
        return _section(
          card,
          colors,
          _Card(
            child: Text(
              line,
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

  Widget _rows(Iterable<(String, String)> rows) => _Card.group(
    children: [
      for (final row in rows)
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: _Metrics.cardPad,
            vertical: _Metrics.inside,
          ),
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
              const SizedBox(width: _Metrics.inside),
              Text(row.$2, style: AppType.amount.copyWith(fontSize: 14)),
            ],
          ),
        ),
    ],
  );

  // -------------------------------------------------------------- customize

  Widget _customizeRow(AppColors colors) {
    return _Card(
      onTap: () {
        Haptics.selection();
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const EditInsightsScreen()),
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
        return Tooltip(
          message: 'Share report',
          child: SizedBox(
            width: 34,
            height: 34,
            child: Material(
              type: MaterialType.transparency,
              child: InkResponse(
                key: const Key('insights-share-button'),
                radius: 17,
                onTap: toggle,
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: open ? colors.selectedFill : colors.surface2,
                  ),
                  child: Center(
                    child: Icon(
                      Icons.ios_share,
                      size: 18,
                      color: open ? colors.accent : colors.textPrimary,
                    ),
                  ),
                ),
              ),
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

  List<InsightCard> _reportSections(ExpenseStore store, InsightData data) {
    final wanted = store.insightReportSections.toSet();
    return InsightCard.values.where((c) {
      if (c == InsightCard.summary || !wanted.contains(c.id)) return false;
      return switch (c) {
        InsightCard.summary => false,
        InsightCard.cashFlow => data.buckets.isNotEmpty,
        InsightCard.whereItWent => data.byCategory.isNotEmpty,
        InsightCard.trend => data.spendDays >= 5,
        InsightCard.movers =>
          _filters.compare != InsightCompare.off &&
              data.previousSpend > 0 &&
              data.movers.isNotEmpty,
        InsightCard.rhythm => data.rhythmBuckets.isNotEmpty,
        InsightCard.loans => store.loans.isNotEmpty,
        InsightCard.largest => data.topExpenses.isNotEmpty,
        InsightCard.howYouPay => data.byPayment.isNotEmpty,
        InsightCard.topNotes => data.byNote.isNotEmpty,
        InsightCard.weekday => data.expenseCount > 0,
        InsightCard.incomeSources => data.byIncomeSource.isNotEmpty,
        InsightCard.personalBusiness =>
          _filters.account == 'all' && data.byLedger.isNotEmpty,
        InsightCard.noSpend => data.totalDays > data.spendDays,
        InsightCard.recurring => data.byNote.isNotEmpty,
        InsightCard.biggestDay => data.biggestDay != null,
        InsightCard.loanAgeing => _oldestOpenLoanLine(store) != null,
        InsightCard.events => data.byEvent.isNotEmpty,
      };
    }).toList();
  }

  InsightReportInfo _reportInfo(ExpenseStore store, InsightData data) {
    return InsightReportInfo(
      data: data,
      hidden: store.hideBalance,
      accountLabel: _accountLabel(store),
      toReceive: _loanTotal(store, borrowed: false, account: _filters.account),
      toReturn: _loanTotal(store, borrowed: true, account: _filters.account),
      accent:
          Theme.of(context).extension<AppColors>()?.accent ??
          DesignTokens.lightAccent,
      generatedAt: DateTime.now(),
      loanAgeingLine: _oldestOpenLoanLine(store),
    );
  }

  /// One line for both the on-page card and the exported report; no loan,
  /// no card.
  String? _oldestOpenLoanLine(ExpenseStore store) {
    final loans = store.ledgerLoans.where((l) => !l.settled).toList()
      ..sort((a, b) => a.dateLent.compareTo(b.dateLent));
    if (loans.isEmpty) return null;
    final oldest = loans.first;
    return '${oldest.person} · '
        '${dayStr(DateTime.fromMillisecondsSinceEpoch(oldest.dateLent))}';
  }

  Future<void> _export(
    BuildContext context,
    ExpenseStore store,
    InsightData data, {
    required bool pdf,
  }) async {
    final info = _reportInfo(store, data);
    final sections = _reportSections(store, data);
    _busy(true);
    try {
      if (pdf) {
        await InsightExporter.sharePdf(context, info: info, sections: sections);
      } else {
        await InsightExporter.shareImage(
          context,
          info: info,
          sections: sections,
        );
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
                const SizedBox(height: _Metrics.inside),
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
                const SizedBox(height: _Metrics.inside),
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
    required this.colors,
    required this.topName,
    required this.topPercent,
  });

  final List<_Slice> slices;
  final AppColors colors;
  final String topName;
  final String topPercent;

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
            width: 108,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  topName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.caption.copyWith(
                    fontSize: _Metrics.captionSmall,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  topPercent,
                  style: AppType.statValue.copyWith(
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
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
    // ~10% of the diameter: thin enough to stay quiet, thick enough to read.
    const stroke = 17.0;
    final radius = math.min(size.width, size.height) / 2 - stroke / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    final total = slices.fold<double>(0, (s, slice) => s + slice.value);
    if (total <= 0) return;
    // One 2dp gap at each segment boundary.
    final gap = 2 / radius;
    var start = -math.pi / 2;
    for (final slice in slices) {
      final sweep = slice.value / total * math.pi * 2;
      if (sweep > gap * 2) {
        canvas.drawArc(
          rect,
          start + gap / 2,
          sweep - gap,
          false,
          Paint()
            ..color = slice.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke,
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
    final muted = colors.textSecondary.withValues(alpha: 0.34);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: height - 44,
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _GuidePainter(color: colors.hairline),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final b in buckets)
                    Expanded(
                      child: Tooltip(
                        triggerMode: TooltipTriggerMode.tap,
                        message: hidden
                            ? 'Amounts hidden'
                            : 'Spent ${money(b.spend)} · Earned ${money(b.income)}',
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final usable = constraints.maxHeight;
                              return Align(
                                alignment: Alignment.bottomCenter,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    if (b.spend > 0)
                                      Container(
                                        width: 14,
                                        height: b.spend / max * usable,
                                        decoration: BoxDecoration(
                                          color: muted,
                                          borderRadius:
                                              const BorderRadius.vertical(
                                                top: Radius.circular(7),
                                              ),
                                        ),
                                      ),
                                    if (b.income > 0) ...[
                                      const SizedBox(width: 3),
                                      Container(
                                        width: 14,
                                        height: b.income / max * usable,
                                        decoration: BoxDecoration(
                                          color: colors.income,
                                          borderRadius:
                                              const BorderRadius.vertical(
                                                top: Radius.circular(7),
                                              ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: _Metrics.inside),
        Row(
          children: [
            for (final b in buckets)
              Expanded(
                child: Text(
                  _label(b),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.caption.copyWith(
                    fontSize: _Metrics.captionSmall,
                    color: colors.textSecondary,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: _Metrics.inside),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _LegendDot(
              color: muted,
              label: 'Spent',
              text: colors.textSecondary,
            ),
            const SizedBox(width: _Metrics.insideWide),
            _LegendDot(
              color: colors.income,
              label: 'Earned',
              text: colors.textSecondary,
            ),
          ],
        ),
      ],
    );
  }

  String _label(InsightBucket b) {
    final d = b.start;
    if (d.day == 1) return appTrendMonthShort(d);
    return '${d.day}';
  }
}

class _GuidePainter extends CustomPainter {
  const _GuidePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.45)
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = size.height - i * (size.height / 3);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _GuidePainter old) => old.color != color;
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({
    required this.color,
    required this.label,
    required this.text,
  });

  final Color color;
  final String label;
  final Color text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Text(
        label,
        style: AppType.caption.copyWith(
          fontSize: _Metrics.captionSmall,
          color: text,
        ),
      ),
    ],
  );
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({
    required this.data,
    required this.colors,
    required this.hidden,
    required this.forecast,
    required this.compare,
  });

  final InsightData data;
  final AppColors colors;
  final bool hidden;
  final bool forecast;
  final bool compare;

  @override
  Widget build(BuildContext context) {
    final endValue = hidden ? hiddenMoney() : money(data.spend);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 148,
          child: CustomPaint(
            painter: _LinePainter(
              current: data.trend,
              previous: compare ? data.previousTrend : const <double>[],
              projected: forecast ? data.projected : null,
              line: colors.textSecondary.withValues(alpha: 0.72),
              accent: colors.accent,
              guide: colors.hairline,
              label: endValue,
              labelColor: colors.textPrimary,
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ],
    );
  }
}

class _LinePainter extends CustomPainter {
  const _LinePainter({
    required this.current,
    required this.previous,
    required this.projected,
    required this.line,
    required this.accent,
    required this.guide,
    required this.label,
    required this.labelColor,
  });

  final List<double> current;
  final List<double> previous;
  final double? projected;
  final Color line;
  final Color accent;
  final Color guide;
  final String label;
  final Color labelColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (current.isEmpty) return;
    final all = [...current, if (projected != null) projected!];
    final max = math.max(1.0, all.fold<double>(0, (m, v) => math.max(m, v)));
    final top = 16.0;
    final bottom = size.height - 20;
    final actualWidth = projected == null ? size.width : size.width * 0.76;
    Offset point(int i, double value, double width) => Offset(
      width * (current.length == 1 ? 1 : i / (current.length - 1)),
      bottom - value / max * (bottom - top),
    );

    // Faint baseline and three horizontal guides.
    final guidePaint = Paint()
      ..color = guide.withValues(alpha: 0.45)
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = bottom - i * (bottom - top) / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), guidePaint);
    }

    if (previous.isNotEmpty) {
      final count = math.min(previous.length, current.length);
      final pts = [
        for (var i = 0; i < count; i++) point(i, previous[i], actualWidth),
      ];
      canvas.drawPath(
        _dashed(Path()..addPolygon(pts, false), 6, 5),
        Paint()
          ..color = guide.withValues(alpha: 0.7)
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke,
      );
    }

    final pts = [
      for (var i = 0; i < current.length; i++)
        point(i, current[i], actualWidth),
    ];
    canvas.drawPath(
      Path()..addPolygon(pts, false),
      Paint()
        ..color = line
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke,
    );

    final end = pts.last;
    if (projected != null) {
      final to = Offset(size.width, bottom - projected! / max * (bottom - top));
      canvas.drawPath(
        _dashed(Path()..addPolygon([end, to], false), 3, 4),
        Paint()
          ..color = line.withValues(alpha: 0.55)
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke,
      );
    }

    canvas.drawCircle(end, 4, Paint()..color = accent);

    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: AppType.caption.copyWith(
          fontSize: _Metrics.captionSmall,
          color: labelColor,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final x = (end.dx - tp.width / 2).clamp(0.0, size.width - tp.width);
    final y = (end.dy - tp.height - 8).clamp(0.0, size.height - tp.height);
    tp.paint(canvas, Offset(x, y));
  }

  Path _dashed(Path path, double dash, double space) {
    final result = Path();
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        final end = d + dash;
        result.addPath(
          metric.extractPath(d, math.min(end, metric.length)),
          Offset.zero,
        );
        d = end + space;
      }
    }
    return result;
  }

  @override
  bool shouldRepaint(covariant _LinePainter old) =>
      old.current != current ||
      old.previous != previous ||
      old.projected != projected ||
      old.label != label;
}

String _percent(double value, double total) {
  if (total <= 0) return '0%';
  final pct = value / total * 100;
  if (pct > 0 && pct < 1) return '<1%';
  return '${pct.round()}%';
}

/// Categorical colours are muted toward the surface so charts stay quiet.
Color _calmColor(Color color, AppColors colors) =>
    Color.lerp(color, colors.card, 0.32) ?? color;

/// Every Insights card is one filled surface step above the page: no border,
/// radius 20, padding 20. [group] draws inset hairlines between rows only.
class _Card extends StatelessWidget {
  const _Card({super.key, required this.child, this.onTap})
    : children = null,
      padding = const EdgeInsets.all(_Metrics.cardPad),
      dividerIndent = 0,
      assert(child != null);

  const _Card.group({required this.children, this.dividerIndent = 0})
    : child = null,
      onTap = null,
      padding = const EdgeInsets.symmetric(
        horizontal: _Metrics.cardPad,
        vertical: _Metrics.inside,
      );

  final Widget? child;
  final List<Widget>? children;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double dividerIndent;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final rows = children;
    Widget content = Padding(
      padding: padding,
      child: rows == null
          ? child!
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  rows[i],
                  if (i != rows.length - 1)
                    Divider(
                      height: 1,
                      thickness: 1,
                      indent: dividerIndent,
                      color: colors.hairline,
                    ),
                ],
              ],
            ),
    );
    if (onTap != null) {
      content = Theme(
        data: Theme.of(context).copyWith(splashFactory: NoSplash.splashFactory),
        child: InkWell(onTap: onTap, child: content),
      );
    }
    return _SoftTap(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(_Metrics.cardRadius),
        ),
        child: Material(type: MaterialType.transparency, child: content),
      ),
    );
  }
}

/// Press feedback without ink: 0.97 scale and a soft opacity dip.
class _SoftTap extends StatefulWidget {
  const _SoftTap({required this.child});

  final Widget child;

  @override
  State<_SoftTap> createState() => _SoftTapState();
}

class _SoftTapState extends State<_SoftTap> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Listener(
      onPointerDown: (_) => setState(() => _pressed = true),
      onPointerUp: (_) => setState(() => _pressed = false),
      onPointerCancel: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed && !reduce ? _Metrics.tapScale : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: AnimatedOpacity(
          opacity: _pressed && !reduce ? 0.85 : 1,
          duration: const Duration(milliseconds: 120),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Cards fade in and slide up 8dp once, 30ms apart in page order.
class _CardEntrance extends StatefulWidget {
  const _CardEntrance({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<_CardEntrance> createState() => _CardEntranceState();
}

class _CardEntranceState extends State<_CardEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _Metrics.cardMotion,
  );

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _controller.value = 1;
    } else {
      Future<void>.delayed(_Metrics.stagger * widget.index, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    child: widget.child,
    builder: (context, child) {
      final t = Curves.easeOut.transform(_controller.value);
      return Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, (1 - t) * 8),
          child: child,
        ),
      );
    },
  );
}

/// Charts animate once with a soft fade/scale; number changes do not replay it.
class _ChartEntrance extends StatefulWidget {
  const _ChartEntrance({required this.child});

  final Widget child;

  @override
  State<_ChartEntrance> createState() => _ChartEntranceState();
}

class _ChartEntranceState extends State<_ChartEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _Metrics.chartMotion,
  );

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    child: widget.child,
    builder: (context, child) {
      final t = Curves.easeOut.transform(_controller.value);
      return Opacity(
        opacity: t,
        child: Transform.scale(scale: 0.96 + 0.04 * t, child: child),
      );
    },
  );
}

/// Keeps the filter row directly under the collapsing title while scrolled.
class _PinnedPillsDelegate extends SliverPersistentHeaderDelegate {
  const _PinnedPillsDelegate({required this.height, required this.child});

  final double height;
  final Widget child;

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  bool shouldRebuild(covariant _PinnedPillsDelegate old) =>
      old.height != height || old.child != child;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => child;
}

/// The symbol is the same size and tone as the number, unlike the older
/// MoneyText treatment used elsewhere in the app.
class _InsightMoney extends StatelessWidget {
  const _InsightMoney(this.value, this.style);

  final double value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Semantics(
    label: money(value),
    child: ExcludeSemantics(
      child: RichText(
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        text: TextSpan(
          text: '${displaySymbol()} ',
          style: style.copyWith(fontFeatures: AppType.tabular),
          children: [
            TextSpan(
              text: moneyNumber(value),
              style: style.copyWith(fontFeatures: AppType.tabular),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A muted caption that is left out entirely when it cannot fit on one line.
class _CaptionIfItFits extends StatelessWidget {
  const _CaptionIfItFits({required this.text, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          maxLines: 1,
          textDirection: Directionality.of(context),
        )..layout(maxWidth: constraints.maxWidth);
        if (painter.didExceedMaxLines) return const SizedBox.shrink();
        return Text(text, maxLines: 1, style: style);
      },
    );
  }
}

class _SectionAction extends StatelessWidget {
  const _SectionAction({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Theme(
      data: Theme.of(context).copyWith(splashFactory: NoSplash.splashFactory),
      child: _SoftTap(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(Spacing.sm),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Spacing.sm,
              vertical: Spacing.xs,
            ),
            child: Text(
              label,
              style: AppType.caption.copyWith(
                fontSize: _Metrics.captionSmall,
                fontWeight: FontWeight.w600,
                color: colors.accent,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Insights' quiet avatar: a plain filled circle with the initial, no ring.
class _InsightAvatarButton extends StatelessWidget {
  const _InsightAvatarButton({
    required this.name,
    required this.onTap,
    required this.tapSize,
  });

  final String name;
  final VoidCallback? onTap;
  final double tapSize;

  String get initial {
    final trimmed = name.trim();
    return trimmed.isEmpty
        ? 'D'
        : String.fromCharCode(trimmed.runes.first).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Tooltip(
      message: 'Settings',
      child: Semantics(
        button: true,
        label: 'Open settings',
        child: SizedBox(
          width: tapSize,
          height: tapSize,
          child: Material(
            type: MaterialType.transparency,
            child: InkResponse(
              onTap: onTap,
              radius: tapSize / 2,
              child: Center(
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: colors.surface2,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text(
                      initial,
                      style: AppType.title.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../home_glance.dart';
import '../home_layout.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/haptics.dart';
import '../theme/shape.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'app_card.dart';
import 'app_snack_bar.dart';
import 'form/form_sheet.dart';
import 'form/sheet_style.dart';
import 'glance_card.dart';
import 'money_label.dart';
import 'reorderable_toggle_list.dart';
import 'section_header.dart';

/// "Edit stack": which small cards share one place on Home, and in what
/// order. Opened by holding the stack and from Edit home; every change is
/// live. Gives back the id of the card last looked at.
Future<String?> showStackSheet(
  BuildContext context, {
  HomeSection? selected,
}) async {
  final store = context.read<ExpenseStore>();
  final messenger = ScaffoldMessenger.of(context);
  var last = selected;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.of(context).surface2,
    barrierColor: SheetStyle.scrimOf(context),
    shape: SheetStyle.shape(context),
    clipBehavior: Clip.antiAlias,
    builder: (_) => ChangeNotifierProvider<ExpenseStore>.value(
      value: store,
      child: _StackSheet(
        selected: selected,
        onSelected: (section) => last = section,
        outside: messenger,
      ),
    ),
  );
  return last?.id;
}

class _StackSheet extends StatefulWidget {
  const _StackSheet({
    required this.selected,
    required this.onSelected,
    required this.outside,
  });

  final HomeSection? selected;
  final ValueChanged<HomeSection> onSelected;

  /// The screen's own messages, for what is said once the sheet has closed.
  final ScaffoldMessengerState outside;

  @override
  State<_StackSheet> createState() => _StackSheetState();
}

class _StackSheetState extends State<_StackSheet>
    with SingleTickerProviderStateMixin {
  final GlobalKey<ScaffoldMessengerState> _messages = GlobalKey();
  late HomeSection? _selected = widget.selected;

  /// Rows that changed place glide there from where they were.
  late final AnimationController _glide = AnimationController(
    vsync: this,
    value: 1,
  );
  final Map<HomeSection, GlobalKey> _rows = {};
  Map<HomeSection, double> _from = const {};

  /// The lifted row: where the finger took it, and how many it has passed.
  bool _lifted = false;
  double? _dragY;
  int _over = 0;

  int? _dataFor;
  AppColors? _dataIn;
  Map<HomeSection, GlanceData?> _data = const {};

  @override
  void dispose() {
    _glide.dispose();
    super.dispose();
  }

  Map<HomeSection, GlanceData?> _glances(ExpenseStore store, AppColors colors) {
    if (_dataFor != store.revision || _dataIn != colors) {
      _dataFor = store.revision;
      _dataIn = colors;
      _data = glancePreviews(store, colors, DateTime.now());
    }
    return _data;
  }

  void _select(HomeSection section) {
    if (section == _selected) return;
    Haptics.selection();
    setState(() => _selected = section);
    widget.onSelected(section);
  }

  double? _top(HomeSection section) {
    final box = _rows[section]?.currentContext?.findRenderObject();
    return box is RenderBox && box.attached
        ? box.localToGlobal(Offset.zero).dy
        : null;
  }

  void _apply(ExpenseStore store, List<HomeSectionSetting> next) {
    final before = {
      for (final s in _rows.keys) s: ?_top(s),
    };
    store.setHomeLayout(next);
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return;
    _from = const {};
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _from = {
          for (final MapEntry(key: s, value: y) in before.entries)
            if (_top(s) case final now? when (now - y).abs() > 1) s: y - now,
        };
      });
      _glide
        ..duration = Motion.base
        ..forward(from: 0);
    });
  }

  void _change(
    ExpenseStore store,
    HomeSection section,
    List<HomeSection> stack,
    String message,
    IconData icon,
  ) {
    final before = [...store.homeLayout];
    final selected = _selected;
    Haptics.selection();
    if (stack.contains(section)) {
      _selected = section;
    } else if (selected == section) {
      final at = homeStackOf(before).indexOf(section);
      _selected = stack.isEmpty
          ? section
          : stack[at.clamp(0, stack.length - 1)];
    }
    if (_selected case final s?) widget.onSelected(s);
    _apply(store, withHomeStack(before, stack));
    AppSnackBar.undo(
      _messages.currentState!,
      message,
      icon: icon,
      onUndo: () {
        if (!mounted) return;
        _selected = selected;
        if (selected != null) widget.onSelected(selected);
        _apply(store, before);
      },
    );
  }

  void _apart(ExpenseStore store) {
    final before = [...store.homeLayout];
    Haptics.selection();
    Navigator.of(context).pop();
    store.setHomeLayout(withHomeStack(before, const [], keep: true));
    AppSnackBar.undo(
      widget.outside,
      'Cards shown separately.',
      icon: AppIcons.stacked,
      onUndo: () => store.setHomeLayout(before),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final store = context.watch<ExpenseStore>();
    final stack = homeStackOf(store.homeLayout);
    final others = [
      for (final s in store.homeLayout)
        if (s.section.stacks && !s.stacked) s,
    ];
    final data = _glances(store, colors);
    final selected = _selected ?? stack.firstOrNull ?? others.first.section;
    final caption = AppType.caption.copyWith(color: colors.textSecondary);
    Widget box(Widget child) => SliverToBoxAdapter(child: child);
    Widget label(String text) => box(
      Padding(
        padding: const EdgeInsets.only(top: Spacing.block, bottom: Spacing.sm),
        child: Text(text, style: caption),
      ),
    );

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.88,
      child: ScaffoldMessenger(
        key: _messages,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: DesignTokens.accountSheetTopPadding),
              SheetStyle.handle(colors),
              const SizedBox(height: Spacing.xs),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.page,
                ),
                child: Row(
                  children: [
                    const Expanded(child: FormSheetTitle('Edit stack')),
                    SectionHeaderAction(
                      'Done',
                      key: const Key('stack-done'),
                      flushEnd: true,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Listener(
                  onPointerMove: _dragged,
                  child: CustomScrollView(
                    slivers: [
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          AppSpacing.page,
                          Spacing.xs,
                          AppSpacing.page,
                          Spacing.block + MediaQuery.paddingOf(context).bottom,
                        ),
                        sliver: SliverMainAxisGroup(
                          slivers: [
                            box(_preview(colors, selected, data[selected])),
                            label('In the stack'),
                            if (stack.isEmpty)
                              box(
                                AppCard(
                                  child: Text(
                                    'Add two or more cards from the list '
                                    'below.',
                                    style: caption,
                                  ),
                                ),
                              )
                            else
                              SliverReorderableList(
                                itemCount: stack.length,
                                proxyDecorator: segmentProxyDecorator(
                                  colors,
                                  AppShape.of(context),
                                  stack.length,
                                ),
                                onReorderStart: (index) {
                                  Haptics.tap();
                                  _lifted = true;
                                  _dragY = null;
                                  _over = 0;
                                },
                                onReorderEnd: (_) => _lifted = false,
                                onReorderItem: (from, to) {
                                  final next = [...stack];
                                  next.insert(to, next.removeAt(from));
                                  store.setHomeLayout(
                                    withHomeStack(store.homeLayout, next),
                                  );
                                },
                                itemBuilder: (context, i) => _row(
                                  colors,
                                  stack[i],
                                  _says(data[stack[i]]),
                                  selected: stack[i] == selected,
                                  first: i == 0,
                                  last: i == stack.length - 1,
                                  drag: i,
                                  onMove: () => _change(
                                    store,
                                    stack[i],
                                    [...stack]..removeAt(i),
                                    '${stack[i].title} taken out.',
                                    AppIcons.takeOut,
                                  ),
                                ),
                              ),
                            if (stack.length == 1)
                              box(
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: Spacing.sm,
                                  ),
                                  child: Text(
                                    'One card stands alone. Add another to '
                                    'swipe between them.',
                                    style: caption,
                                  ),
                                ),
                              ),
                            if (others.isNotEmpty) label('Add a card'),
                            SliverList.builder(
                              itemCount: others.length,
                              itemBuilder: (context, i) => _row(
                                colors,
                                others[i].section,
                                others[i].visible
                                    ? 'On Home, in its own place'
                                    : _says(data[others[i].section]),
                                selected: others[i].section == selected,
                                first: i == 0,
                                last: i == others.length - 1,
                                onMove: () => _change(
                                  store,
                                  others[i].section,
                                  [...stack, others[i].section],
                                  '${others[i].section.title} added.',
                                  AppIcons.putIn,
                                ),
                              ),
                            ),
                            if (stack.isNotEmpty)
                              box(
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: Spacing.md,
                                  ),
                                  child: Center(
                                    child: SectionHeaderAction(
                                      'Show cards separately',
                                      key: const Key('stack-apart'),
                                      onPressed: () => _apart(store),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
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
  }

  static String _says(GlanceData? data) => data == null
      ? 'Nothing to show yet'
      : '${data.figure} ${data.unit}'.trim();

  /// A light tick for each row the dragged one passes.
  void _dragged(PointerMoveEvent event) {
    if (!_lifted) return;
    final row = _rows.values
        .map((k) => k.currentContext?.size?.height)
        .nonNulls
        .firstOrNull;
    final from = _dragY ??= event.position.dy;
    if (row == null) return;
    final over = ((event.position.dy - from) / row).round();
    if (over == _over) return;
    _over = over;
    Haptics.selection();
  }

  Widget _preview(AppColors colors, HomeSection section, GlanceData? data) {
    return Semantics(
      label: section.title,
      child: AppCard(
        padding: kGlancePadding,
        child: SizedBox(
          height: GlanceMetrics.of(context).inside,
          child: AnimatedSwitcher(
            duration: Motion.of(context, Motion.fast),
            child: KeyedSubtree(
              key: ValueKey(section),
              child: data == null
                  ? Center(
                      child: Text(
                        '${section.title} shows up on Home once there is '
                        'something in it.',
                        textAlign: TextAlign.center,
                        style: AppType.caption.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    )
                  : IgnorePointer(
                      child: GlanceBody(title: section.title, data: data),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(
    AppColors colors,
    HomeSection section,
    String says, {
    required bool selected,
    required bool first,
    required bool last,
    required VoidCallback onMove,
    int? drag,
  }) {
    final row = Material(
      type: MaterialType.transparency,
      child: Ink(
        color: selected
            ? colors.accent.withValues(alpha: DesignTokens.cardStackSelected)
            : null,
        child: InkWell(
          key: Key('stack-row-${section.id}'),
          onTap: () => _select(section),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: DesignTokens.cardStackRow,
            ),
            child: Row(
              children: [
                if (drag == null)
                  const SizedBox(width: Spacing.lg)
                else
                  Semantics(
                    container: true,
                    label: 'Reorder ${section.title}',
                    button: true,
                    child: ReorderableDragStartListener(
                      index: drag,
                      child: SizedBox.square(
                        dimension: Sizes.minTap,
                        child: Icon(
                          AppIcons.dragHandle,
                          size: 22,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                if (drag != null) const SizedBox(width: Spacing.xs),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        section.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.body.copyWith(
                          fontWeight: FontWeight.w500,
                          color: colors.textPrimary,
                        ),
                      ),
                      MoneyLabel(
                        says,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.caption.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: Key('stack-move-${section.id}'),
                  onPressed: onMove,
                  tooltip: drag == null
                      ? 'Add ${section.title}'
                      : 'Take out ${section.title}',
                  constraints: const BoxConstraints.tightFor(
                    width: Sizes.minTap,
                    height: Sizes.minTap,
                  ),
                  icon: Icon(
                    drag == null ? AppIcons.putIn : AppIcons.takeOut,
                    size: 22,
                    color: drag == null ? colors.accent : colors.textSecondary,
                  ),
                ),
                const SizedBox(width: Spacing.xs),
              ],
            ),
          ),
        ),
      ),
    );
    return AnimatedBuilder(
      key: ValueKey(section),
      animation: _glide,
      child: AppCardSegment(
        key: _rows.putIfAbsent(section, GlobalKey.new),
        first: first,
        last: last,
        dividerIndent: drag == null ? Spacing.lg : Sizes.minTap + Spacing.xs,
        child: row,
      ),
      builder: (context, child) => Transform.translate(
        offset: Offset(
          0,
          (_from[section] ?? 0) *
              (1 - Curves.easeOutCubic.transform(_glide.value)),
        ),
        child: child,
      ),
    );
  }
}

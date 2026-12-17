// Android launcher shortcut target: an in-app list of every Dhadda widget.
// Android has no public API to open the launcher's own widget picker, so we
// list our AppWidget providers and ask the launcher to pin the chosen one.
import 'package:flutter/material.dart';
import '../theme/app_icons.dart';

import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widget_picker_bridge.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/empty_state.dart';
import '../widgets/loading_placeholder.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/settings_row.dart';

const _manualHint = 'Long-press your home screen to add a widget.';

const _fallbackDescriptions = <String, String>{
  'TodayWidget': "Today's spending at a glance.",
  'MonthWidget': 'Spent, income and balance for this month.',
  'QuickAddWidget': 'Open expense, income or lent entry in one tap.',
  'LentWidget': 'Money still to receive and to return.',
  'StripWidget': 'This month at a glance.',
  'TopSpendWidget': 'Your biggest categories this month.',
  'RecentWidget': 'Your latest entries.',
  'PeopleWidgetProvider': 'Three people you owe or who owe you.',
  'WeekWidgetProvider': 'Seven-day spending chart for this week.',
};

String _shortName(String component) => component.split('.').last;

IconData _widgetIcon(String component) => switch (_shortName(component)) {
      'TodayWidget' => AppIcons.widgetToday,
      'MonthWidget' => AppIcons.calendar,
      'QuickAddWidget' => AppIcons.widgetQuickAdd,
      'LentWidget' => AppIcons.loan,
      'StripWidget' => AppIcons.widgetStrip,
      'TopSpendWidget' => AppIcons.insightChart,
      'RecentWidget' => AppIcons.widgetRecent,
      'PeopleWidgetProvider' => AppIcons.widgetPeople,
      'WeekWidgetProvider' => AppIcons.widgetWeek,
      _ => AppIcons.widgets,
    };

/// Launcher cells from a provider's minimum size in dp: Android sizes a
/// widget as 70n - 30, so 110dp is two cells.
int _cells(int dp) => ((dp + 30) / 70).round().clamp(1, 6);

/// Lists all home-screen widgets published by this app and pins the one the
/// user taps. Nothing is placed without the launcher's confirmation.
class WidgetPickerScreen extends StatefulWidget {
  const WidgetPickerScreen({super.key});

  @override
  State<WidgetPickerScreen> createState() => _WidgetPickerScreenState();
}

class _WidgetPickerScreenState extends State<WidgetPickerScreen> {
  late final Future<List<WidgetEntry>> _widgets;
  final ScrollController _scroll = ScrollController();
  bool _supported = false;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _widgets = WidgetPickerBridge.list();
    WidgetPickerBridge.supported().then((ok) {
      if (mounted) setState(() => _supported = ok);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _pin(WidgetEntry entry) async {
    if (!_busy.add(entry.component)) return;
    try {
      final ok = await WidgetPickerBridge.pin(entry.component);
      if (!mounted) return;
      AppSnackBar.show(
        context,
        ok
            ? 'Approve placing ${entry.label} on your home screen.'
            : 'This launcher cannot place widgets for you. $_manualHint',
      );
    } finally {
      _busy.remove(entry.component);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        children: [
          PageTopBar(title: 'Widgets', scrollController: _scroll),
          Expanded(
            child: FutureBuilder<List<WidgetEntry>>(
              future: _widgets,
              builder: (context, snapshot) {
                final entries = snapshot.data ?? const <WidgetEntry>[];
                return LoadingGate(
                  loading: !snapshot.hasData && !snapshot.hasError,
                  placeholder: (_) => const Padding(
                    padding: EdgeInsets.fromLTRB(
                      Spacing.screen,
                      Spacing.sm,
                      Spacing.screen,
                      0,
                    ),
                    child: LoadingBlock(height: 168, radius: Radii.cardLarge),
                  ),
                  builder: (context) => ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(
                      Spacing.screen,
                      Spacing.sm,
                      Spacing.screen,
                      Spacing.block,
                    ),
                    children: [
                      if (entries.isEmpty)
                        EmptyState(
                          icon: AppIcons.widgets,
                          title: 'No widgets available',
                          message: _manualHint,
                        )
                      else ...[
                        AppCard.group(
                          dividerIndent: kSettingsTextInset,
                          children: [
                            for (final entry in entries)
                              SettingsRow(
                                key: Key('widget-${_shortName(entry.component)}'),
                                icon: _widgetIcon(entry.component),
                                title: entry.label,
                                subtitle: entry.description.isNotEmpty
                                    ? entry.description
                                    : _fallbackDescriptions[
                                        _shortName(entry.component)
                                      ],
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (entry.width > 0)
                                      Text(
                                        '${_cells(entry.width)}×'
                                        '${_cells(entry.height)}',
                                        style: AppType.caption.copyWith(
                                          color: colors.textSecondary,
                                        ),
                                      ),
                                    const SizedBox(width: Spacing.sm),
                                    Icon(
                                      AppIcons.add,
                                      size: 20,
                                      color: colors.accent,
                                    ),
                                  ],
                                ),
                                onTap: () => _pin(entry),
                              ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: Spacing.sm),
                          child: Text(
                            _supported
                                ? 'Tap one to place it on your home screen.'
                                : _manualHint,
                            style: AppType.caption.copyWith(
                              color: colors.textSecondary,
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
        ],
      ),
    );
  }
}

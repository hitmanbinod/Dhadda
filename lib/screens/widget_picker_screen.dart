// Android launcher shortcut target: an in-app list of every Dhadda widget.
// Android has no public API to open the launcher's own widget picker, so we
// list our AppWidget providers and ask the launcher to pin the chosen one.
import 'package:flutter/material.dart';
import '../theme/app_icons.dart';
import '../theme/icon_tokens.dart';

import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widget_picker_bridge.dart';
import '../widgets/app_card.dart';
import '../widgets/page.dart';

const _manualHint = 'Long-press home screen';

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
      'TodayWidget' => Icons.today_outlined,
      'MonthWidget' => AppIcons.calendar,
      'QuickAddWidget' => Icons.add_circle_outline,
      'LentWidget' => AppIcons.loan,
      'StripWidget' => Icons.view_week_outlined,
      'TopSpendWidget' => AppIcons.insightChart,
      'RecentWidget' => Icons.history,
      'PeopleWidgetProvider' => Icons.people_outline,
      'WeekWidgetProvider' => Icons.show_chart,
      _ => AppIcons.widgets,
    };

/// Lists all home-screen widgets published by this app and pins the one the
/// user taps. Nothing is placed without the launcher's confirmation.
class WidgetPickerScreen extends StatefulWidget {
  const WidgetPickerScreen({super.key});

  @override
  State<WidgetPickerScreen> createState() => _WidgetPickerScreenState();
}

class _WidgetPickerScreenState extends State<WidgetPickerScreen> {
  late final Future<List<WidgetEntry>> _widgets;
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

  Future<void> _pin(WidgetEntry entry) async {
    if (!_busy.add(entry.component)) return;
    try {
      final ok = await WidgetPickerBridge.pin(entry.component);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'Approve placing ${entry.label} on your home screen.'
                : 'This launcher cannot auto-place widgets. $_manualHint',
          ),
        ),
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
      appBar: AppBar(title: const Text('Widgets')),
      body: FutureBuilder<List<WidgetEntry>>(
        future: _widgets,
        builder: (context, snapshot) {
          final entries = snapshot.data ?? const <WidgetEntry>[];
          return ListView(
            padding: pageInsets(context),
            children: [
              Text(
                'Tap to place',
                style: AppType.body.copyWith(color: colors.textSecondary),
              ),
              const SizedBox(height: Spacing.md),
              if (!_supported)
                Padding(
                  padding: const EdgeInsets.only(bottom: Spacing.block),
                  child: AppCard(
                    child: Text(
                      _manualHint,
                      style: AppType.caption.copyWith(color: colors.textSecondary),
                    ),
                  ),
                ),
              for (final entry in entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: Spacing.block),
                  child: AppCard(
                    padding: EdgeInsets.zero,
                    onTap: () => _pin(entry),
                    child: ListTile(
                      leading: CircleAvatar(
                        radius: AppIconLiterals.widgetPickerAvatarRadius,
                        backgroundColor: colors.accent.withValues(alpha: 0.14),
                        child: Icon(
                          _widgetIcon(entry.component),
                          color: colors.accent,
                          size: Sizes.iconGlyph,
                        ),
                      ),
                      title: Text(entry.label, style: AppType.button),
                      subtitle: Text(
                        entry.description.isNotEmpty
                            ? entry.description
                            : _fallbackDescriptions[_shortName(entry.component)] ??
                                '',
                        style: AppType.caption.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                      trailing: Text(
                        entry.width > 0
                            ? '${entry.width}×${entry.height} dp'
                            : '',
                        style: AppType.caption.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              if (snapshot.hasData && entries.isEmpty)
                AppCard(
                  child: Text(
                    'No widgets are available on this device. '
                    '$_manualHint',
                    style: AppType.caption.copyWith(color: colors.textSecondary),
                  ),
                ),
              const SizedBox(height: Spacing.sm),
              Text(
                _manualHint,
                style: AppType.caption.copyWith(color: colors.textSecondary),
              ),
            ],
          );
        },
      ),
    );
  }
}

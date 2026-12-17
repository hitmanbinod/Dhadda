import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../insight_layout.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/reorderable_toggle_list.dart';
import '../widgets/top_bar_action.dart';

/// Pushed "Edit insights": drag to reorder, switch cards on or off. Every
/// change is persisted through the store, so the page behind it updates live.
/// Reset sits in the header and can be undone.
class EditInsightsScreen extends StatefulWidget {
  const EditInsightsScreen({super.key});

  @override
  State<EditInsightsScreen> createState() => _EditInsightsScreenState();
}

class _EditInsightsScreenState extends State<EditInsightsScreen> {
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _reset(ExpenseStore store) {
    final before = [...store.insightLayout];
    store.resetInsightLayout();
    AppSnackBar.undo(
      ScaffoldMessenger.of(context),
      'Insights reset to default.',
      onUndo: () => store.setInsightLayout(before),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final layout = store.insightLayout;

    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            PageTopBar(
              backKey: const Key('edit-insights-back'),
              title: 'Edit insights',
              scrollController: _scroll,
              actions: [
                TopBarAction(
                  key: const Key('edit-insights-reset'),
                  icon: AppIcons.restart,
                  tooltip: 'Reset',
                  onPressed: () => _reset(store),
                ),
              ],
            ),
            Expanded(
              child: ReorderableToggleList(
                controller: _scroll,
                rowKeyPrefix: 'edit-insight-',
                switchKeyPrefix: 'edit-insight-switch-',
                items: [
                  for (final s in layout)
                    ToggleListItem(
                      id: s.card.id,
                      title: s.card.title,
                      description: s.card.description,
                      visible: s.visible,
                    ),
                ],
                onReorder: (oldIndex, newIndex) => store.setInsightLayout(
                  moveInsightCard(layout, oldIndex, newIndex),
                ),
                onToggle: (index, value) {
                  final next = [...store.insightLayout];
                  next[index] = next[index].copyWith(visible: value);
                  store.setInsightLayout(next);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

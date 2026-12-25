import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../home_layout.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/reorderable_toggle_list.dart';
import '../widgets/segmented_tabs.dart';
import '../widgets/top_bar_action.dart';

/// Pushed "Edit home": drag to reorder, switch sections on or off. Every
/// change goes straight to the store, so the Home behind it updates live.
/// Reset sits in the header and can be undone.
class EditHomeScreen extends StatefulWidget {
  const EditHomeScreen({super.key});

  @override
  State<EditHomeScreen> createState() => _EditHomeScreenState();
}

class _EditHomeScreenState extends State<EditHomeScreen> {
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _reset(ExpenseStore store) {
    final before = [...store.homeLayout];
    final ring = store.homeRing;
    store.resetHomeLayout();
    store.setHomeRing(false);
    AppSnackBar.undo(
      ScaffoldMessenger.of(context),
      'Home reset to default.',
      onUndo: () {
        store.setHomeLayout(before);
        store.setHomeRing(ring);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final layout = store.homeLayout;

    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            PageTopBar(
              backKey: const Key('edit-home-back'),
              title: 'Edit home',
              scrollController: _scroll,
              actions: [
                TopBarAction(
                  key: const Key('edit-home-reset'),
                  icon: AppIcons.restart,
                  tooltip: 'Reset',
                  onPressed: () => _reset(store),
                ),
              ],
            ),
            Expanded(
              child: ReorderableToggleList(
                controller: _scroll,
                rowKeyPrefix: 'edit-home-',
                switchKeyPrefix: 'edit-home-switch-',
                items: [
                  for (final s in layout)
                    ToggleListItem(
                      id: s.section.id,
                      title: s.section.title,
                      description: s.section.description,
                      visible: s.section.locked ? true : s.visible,
                      locked: s.section.locked,
                      below: s.section == HomeSection.categories && s.visible
                          ? SegmentedTabs(
                              key: const Key('edit-home-chart'),
                              labels: const ['Bar', 'Half ring'],
                              selectedIndex: store.homeRing ? 1 : 0,
                              onChanged: (i) => store.setHomeRing(i == 1),
                            )
                          : null,
                    ),
                ],
                onReorder: (oldIndex, newIndex) => store.setHomeLayout(
                  moveHomeSectionInLayout(layout, oldIndex, newIndex),
                ),
                onToggle: (index, value) {
                  final next = [...store.homeLayout];
                  next[index] = next[index].copyWith(visible: value);
                  store.setHomeLayout(next);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

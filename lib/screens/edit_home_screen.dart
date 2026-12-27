import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../home_layout.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/reorderable_toggle_list.dart';
import '../widgets/segmented_tabs.dart';
import '../widgets/stack_sheet.dart';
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
    store.setHomeRing(true);
    AppSnackBar.undo(
      ScaffoldMessenger.of(context),
      'Home reset to default.',
      onUndo: () {
        store.setHomeLayout(before);
        store.setHomeRing(ring);
      },
    );
  }

  ToggleListItem _stackRow(BuildContext context, List<HomeSection> stack) {
    final names = [for (final s in stack) s.title];
    return ToggleListItem(
      id: 'stack',
      title: 'Card stack',
      description: switch (names.length) {
        0 => 'Small cards in one place. Swipe between them.',
        < 4 => names.join(', '),
        _ => '${names[0]}, ${names[1]} and ${names.length - 2} more',
      },
      visible: true,
      fixed: stack.isEmpty,
      onOpen: () => showStackSheet(context),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final layout = store.homeLayout;
    final rows = homeRows(layout);
    final stack = homeStackOf(layout);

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
                  for (final row in rows)
                    if (row.first.stacked)
                      _stackRow(context, stack)
                    else
                      ToggleListItem(
                        id: row.first.section.id,
                        title: row.first.section.title,
                        description: row.first.section.description,
                        visible: row.first.section.locked || row.first.visible,
                        locked: row.first.section.locked,
                        below:
                            row.first.section == HomeSection.categories &&
                                row.first.visible
                            ? SegmentedTabs(
                                key: const Key('edit-home-chart'),
                                labels: const ['Bar', 'Half ring'],
                                selectedIndex: store.homeRing ? 1 : 0,
                                onChanged: (i) => store.setHomeRing(i == 1),
                              )
                            : null,
                      ),
                  // Nothing in it yet: it has no place to move.
                  if (stack.isEmpty) _stackRow(context, stack),
                ],
                onReorder: (oldIndex, newIndex) => store.setHomeLayout(
                  moveHomeSectionInLayout(layout, oldIndex, newIndex),
                ),
                onToggle: (index, value) {
                  final section = rows[index].first.section;
                  store.setHomeLayout([
                    for (final s in store.homeLayout)
                      s.section == section ? s.copyWith(visible: value) : s,
                  ]);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

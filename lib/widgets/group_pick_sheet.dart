import 'package:flutter/material.dart';

import '../screens/new_group_screen.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/palette.dart';
import 'app_card.dart';
import 'form/form.dart';
import 'group_widgets.dart';

/// "Add to group": every group, then "New group". Returns the picked or newly
/// made group's id, or null when dismissed.
Future<String?> pickGroupToAddSheet(BuildContext context, ExpenseStore store) =>
    showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).surface2,
      barrierColor: SheetStyle.scrimOf(context),
      shape: SheetStyle.shape(context),
      builder: (sheet) {
        final colors = AppColors.of(sheet);
        return FormSheetShell(
          title: 'Add to group',
          subtitle: 'You paid, split equally. You can change it in the group.',
          footer: null,
          children: [
            AppCard.group(
              dividerIndent: GroupRow.dividerIndent,
              children: [
                for (final group in store.groups)
                  GroupRow(
                    key: Key('bulk-group-${group.id}'),
                    leading: GroupKindTile(
                      kind: store.groupKindOf(group.kind),
                    ),
                    title: group.name,
                    subtitle: groupMemberSummary(group),
                    onTap: () => Navigator.of(sheet).pop(group.id),
                  ),
                GroupRow(
                  key: const Key('bulk-group-new'),
                  leading: groupIconTile(AppIcons.add, colors.accent),
                  title: 'New group',
                  titleColor: colors.accent,
                  onTap: () async {
                    final id = await Navigator.of(sheet).push<String>(
                      MaterialPageRoute(
                        builder: (_) =>
                            NewGroupScreen(store: store, returnId: true),
                      ),
                    );
                    if (id != null && sheet.mounted) {
                      Navigator.of(sheet).pop(id);
                    }
                  },
                ),
              ],
            ),
          ],
        );
      },
    );

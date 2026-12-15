import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widgets/form/form.dart';
import '../widgets/page.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/delete.dart';

const _types = ['cash', 'bank', 'card', 'wallet', 'other'];

/// Soft tint for a payment-method dot. Zero colour falls back to the accent.
Color accountTint(AppColors colors, Account a) =>
    a.color == 0 ? colors.accent : Color(a.color);

/// Settings > Money > Payment methods. Ordered, per-device labels for how you
/// pay — no balances are stored or shown here.
class AccountsScreen extends StatelessWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final colors = AppColors.of(context);
    final gutter = pageInsets(context, vertical: 0).left;
    final sorted = store.activeAccounts;
    final archived = store.accounts.where((a) => a.archived).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final lastActive = sorted.length <= 1;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                gutter - Spacing.sm,
                Spacing.sm,
                gutter,
                0,
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(AppIcons.back, color: colors.textPrimary),
                  ),
                  const SizedBox(width: Spacing.xs),
                  Expanded(
                    child: Text(
                      'Payment methods',
                      style: AppType.largeTitle.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: pageInsets(context),
                children: [
                  Text(
                    'Payment methods',
                    style: AppType.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: Spacing.md),
                  if (sorted.isEmpty)
                    Semantics(
                      label: 'No payment methods',
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: Spacing.lg,
                        ),
                        child: Text(
                          'No payment methods',
                          style: AppType.body.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                    )
                  else
                    ReorderableListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      buildDefaultDragHandles: false,
                      itemCount: sorted.length,
                      onReorderItem: (oldIndex, newIndex) =>
                          store.reorderAccounts(oldIndex, newIndex),
                      itemBuilder: (context, index) {
                        final a = sorted[index];
                        final entries = store.accountEntryCount(a.id);
                        return Semantics(
                          key: ValueKey(a.id),
                          label: '${a.name}, ${a.type}, $entries entries',
                          child: ListTile(
                            onLongPress: () => _edit(context, store, a),
                            leading: ReorderableDragStartListener(
                              index: index,
                              child: SizedBox(
                                width: Sizes.minTap,
                                height: Sizes.minTap,
                                child: Icon(
                                  AppIcons.dragHandle,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ),
                            title: Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  margin: const EdgeInsets.only(right: 8),
                                  decoration: BoxDecoration(
                                    color: accountTint(colors, a),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                Expanded(
                                  child: Text(a.name, style: AppType.title),
                                ),
                              ],
                            ),
                            subtitle: Text(
                              '${_typeLabel(a.type)} · $entries ${entries == 1 ? 'entry' : 'entries'}',
                              style: AppType.caption,
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  key: Key('account-delete-${a.id}'),
                                  tooltip: 'Delete',
                                  icon: const Icon(AppIcons.delete),
                                  onPressed: () => _delete(context, store, a),
                                ),
                                IconButton(
                                  tooltip: 'Archive',
                                  icon: const Icon(AppIcons.archive),
                                  onPressed: lastActive
                                      ? () => _say(
                                          context,
                                          'Keep at least one active payment method.',
                                        )
                                      : () => store.archiveAccount(a.id),
                                ),
                                IconButton(
                                  tooltip: 'Merge into another',
                                  icon: const Icon(AppIcons.merge),
                                  onPressed: () => _merge(context, store, a),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  const SizedBox(height: Spacing.md),
                  FilledButton.icon(
                    onPressed: () => _edit(context, store, null),
                    icon: const Icon(AppIcons.add),
                    label: const Text('Add'),
                  ),
                  const SizedBox(height: Spacing.lg),
                  Text(
                    'Archive or merge',
                    style: AppType.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                  if (archived.isNotEmpty) ...[
                    const SizedBox(height: Spacing.md),
                    Semantics(
                      header: true,
                      child: Text(
                        'Archived',
                        style: AppType.captionStrong.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                    for (final a in archived)
                      Semantics(
                        label: '${a.name}, archived',
                        child: ListTile(
                          key: ValueKey('archived-${a.id}'),
                          leading: Icon(AppIcons.archive,
                              color: colors.textSecondary),
                          title: Text(a.name),
                          subtitle: Text(
                            '${store.accountEntryCount(a.id)} entries · hidden from pickers',
                            style: AppType.caption,
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextButton(
                                onPressed: () => store.updateAccount(
                                  a.copyWith(archived: false),
                                ),
                                child: const Text('Unarchive'),
                              ),
                              TextButton(
                                onPressed: () => _merge(context, store, a),
                                child: const Text('Merge'),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The kind under each name, as the Add screen's tiles name it.
  static String _typeLabel(String type) => switch (type) {
    'cash' => 'Cash',
    'bank' => 'Bank',
    'card' => 'Card',
    'wallet' || 'ewallet' => 'E-wallet',
    _ => type,
  };

  void _say(BuildContext context, String message) =>
      AppSnackBar.show(context, message);

  Future<void> _delete(
    BuildContext context,
    ExpenseStore store,
    Account a,
  ) async {
    final entries = store.accountEntryCount(a.id);
    if (entries > 0) {
      _say(
        context,
        'Has $entries ${entries == 1 ? 'entry' : 'entries'}: '
        'archive it or merge it into another payment method.',
      );
      return;
    }
    if (store.activeAccounts.length <= 1) {
      _say(context, 'The last active payment method cannot be deleted.');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${a.name}?'),
        content: const Text(
          'This payment method has no entries. It will be removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('account-delete-confirm'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      if (!context.mounted) return;
      final done = await deletePaymentWithUndo(context, store, a);
      if (!done && context.mounted) {
        _say(context, 'This payment method can no longer be deleted.');
      }
    }
  }

  Future<void> _edit(
    BuildContext context,
    ExpenseStore store,
    Account? account,
  ) async {
    final adding = account == null;
    final choice = await showFormSheet(
      context,
      title: adding ? 'New payment method' : 'Edit payment method',
      namePlaceholder: 'Name',
      iconSet: FormIconSet.none,
      cta: adding ? 'Create' : 'Save',
      initialName: account?.name ?? '',
      showTypePicker: true,
      initialType: account?.type ?? _types.first,
      typeOptions: _types,
      typeKey: const Key('account-type-picker'),
      showColorPicker: true,
      initialColorValue: account?.color ?? 0,
      colorKeyPrefix: 'account-color',
      useDefaultLabel: 'Use default colour',
      onUseDefault: () {},
    );
    if (choice == null || choice.name.isEmpty) return;
    final color = choice.colorValue ?? 0;
    if (adding) {
      await store.addAccount(choice.name, choice.type, color: color);
    } else {
      await store.updateAccount(
        account.copyWith(name: choice.name, type: choice.type, color: color),
      );
    }
  }

  Future<void> _merge(
    BuildContext context,
    ExpenseStore store,
    Account source,
  ) async {
    final targets = store.activeAccounts
        .where((a) => a.id != source.id)
        .toList();
    if (targets.isEmpty) {
      _say(context, 'There is no other active payment method to merge into.');
      return;
    }
    final choice = await showFormSheet(
      context,
      title: 'Merge',
      subtitle: source.name,
      namePlaceholder: '',
      iconSet: FormIconSet.none,
      cta: 'Merge',
      showNameField: false,
      pickers: [
        FormSheetPicker(
          id: 'target',
          label: 'Target method',
          initialValue: targets.first.id,
          fieldKey: const Key('merge-target-picker'),
          options: [
            for (final a in targets)
              FormSheetPickerOption(
                value: a.id,
                label: a.name,
                icon: renderPaymentIcon(a.type),
              ),
          ],
        ),
      ],
    );
    if (choice == null) return;
    final target = choice.pickers['target'];
    if (target != null) await store.mergeAccount(source.id, target);
  }
}

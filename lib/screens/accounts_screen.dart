import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/shape.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/delete.dart';
import '../widgets/empty_state.dart';
import '../widgets/form/form.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/menu_row.dart';
import '../widgets/popup_menu.dart';
import '../widgets/reorderable_toggle_list.dart';
import '../widgets/settings_row.dart';
import '../widgets/top_bar_action.dart';

const _types = ['cash', 'bank', 'card', 'wallet', 'other'];

/// Soft tint for a payment-method dot. Zero colour falls back to the accent.
Color accountTint(AppColors colors, Account a) =>
    a.color == 0 ? colors.accent : Color(a.color);

/// Settings > Money > Payment methods. Ordered, per-device labels for how you
/// pay: no balances are stored or shown here. Rows are one grouped card; tap
/// edits, long-press and drag reorders, the three-dots archives, merges or
/// deletes.
class AccountsScreen extends StatefulWidget {
  const AccountsScreen({super.key});

  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final colors = AppColors.of(context);
    final sorted = store.activeAccounts;
    final archived = store.accounts.where((a) => a.archived).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final lastActive = sorted.length <= 1;

    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            PageTopBar(
              title: 'Payment methods',
              scrollController: _scroll,
              actions: [
                TopBarAction(
                  key: const Key('payment-add'),
                  icon: AppIcons.add,
                  tooltip: 'Add payment method',
                  onPressed: () => _edit(context, store, null),
                ),
              ],
            ),
            Expanded(
              child: sorted.isEmpty && archived.isEmpty
                  ? EmptyStateFill(
                      icon: renderPaymentIcon('wallet'),
                      title: 'No payment methods',
                      message: 'Add one to choose it on entries.',
                      actionLabel: 'Add payment method',
                      actionIcon: AppIcons.add,
                      onAction: () => _edit(context, store, null),
                    )
                  : ListView(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(
                        Spacing.screen,
                        Spacing.sm,
                        Spacing.screen,
                        Spacing.block,
                      ),
                      children: [
                        if (sorted.isNotEmpty)
                          ReorderableListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            buildDefaultDragHandles: true,
                            itemCount: sorted.length,
                            proxyDecorator: segmentProxyDecorator(
                              colors,
                              AppShape.of(context),
                              sorted.length,
                            ),
                            onReorderItem: (oldIndex, newIndex) =>
                                store.reorderAccounts(oldIndex, newIndex),
                            itemBuilder: (context, index) {
                              final a = sorted[index];
                              final entries = store.accountEntryCount(a.id);
                              return AppCardSegment(
                                key: ValueKey(a.id),
                                first: index == 0,
                                last: index == sorted.length - 1,
                                dividerIndent: kSettingsTextInset,
                                child: MenuRow(
                                  icon: renderPaymentIcon(a.type),
                                  iconColor: accountTint(colors, a),
                                  title: a.name,
                                  subtitle: '${_typeLabel(a.type)} · '
                                      '${_entries(entries)}',
                                  semanticLabel: '${a.name}, '
                                      '${_typeLabel(a.type)}, '
                                      '${_entries(entries)}',
                                  menuTooltip: 'More for ${a.name}',
                                  onTap: () => _edit(context, store, a),
                                  menu: [
                                    PopupItem(
                                      icon: AppIcons.archive,
                                      label: 'Archive',
                                      onTap: lastActive
                                          ? () => _say(
                                              context,
                                              'Keep at least one active '
                                              'payment method.',
                                            )
                                          : () => store.archiveAccount(a.id),
                                    ),
                                    PopupItem(
                                      icon: AppIcons.merge,
                                      label: 'Merge',
                                      onTap: () => _merge(context, store, a),
                                    ),
                                    PopupItem(
                                      itemKey: Key('account-delete-${a.id}'),
                                      icon: AppIcons.delete,
                                      label: 'Delete',
                                      color: colors.expense,
                                      dividerBefore: true,
                                      onTap: () => _delete(context, store, a),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        if (sorted.length > 1)
                          Padding(
                            padding: const EdgeInsets.only(top: Spacing.sm),
                            child: Text(
                              'Drag to reorder',
                              style: AppType.caption.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                          ),
                        if (archived.isNotEmpty) ...[
                          const SettingsSectionTitle('Archived'),
                          AppCard.group(
                            dividerIndent: kSettingsTextInset,
                            children: [
                              for (final a in archived)
                                MenuRow(
                                  key: ValueKey('archived-${a.id}'),
                                  icon: AppIcons.archive,
                                  iconColor: colors.textSecondary,
                                  title: a.name,
                                  subtitle: _entries(
                                    store.accountEntryCount(a.id),
                                  ),
                                  semanticLabel: '${a.name}, archived',
                                  menuTooltip: 'More for ${a.name}',
                                  dimmed: true,
                                  menu: [
                                    PopupItem(
                                      icon: AppIcons.restart,
                                      label: 'Unarchive',
                                      onTap: () => store.updateAccount(
                                        a.copyWith(archived: false),
                                      ),
                                    ),
                                    PopupItem(
                                      icon: AppIcons.merge,
                                      label: 'Merge',
                                      onTap: () => _merge(context, store, a),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: Spacing.sm),
                            child: Text(
                              'Hidden from pickers',
                              style: AppType.caption.copyWith(
                                color: colors.textSecondary,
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

  static String _entries(int n) => '$n ${n == 1 ? 'entry' : 'entries'}';

  /// The kind under each name, as the Add screen's tiles name it.
  static String _typeLabel(String type) => switch (type) {
    'cash' => 'Cash',
    'bank' => 'Bank',
    'card' => 'Card',
    'wallet' || 'ewallet' => 'E-wallet',
    'other' => 'Other',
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
    if (store.accountPaysBill(a.id)) {
      _say(context, 'A bill uses this payment method. Change the bill first.');
      return;
    }
    if (store.activeAccounts.length <= 1) {
      _say(context, 'The last active payment method cannot be deleted.');
      return;
    }
    final ok = await showDeleteConfirm(
      context,
      title: 'Delete ${a.name}',
      body: 'This payment method has no entries. It will be removed.',
      confirmKey: const Key('account-delete-confirm'),
    );
    if (ok) {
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
      title: 'Merge payment method',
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

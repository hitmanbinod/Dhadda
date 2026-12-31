import 'dart:async';

import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/top_bar_tokens.dart';
import '../theme/tokens.g.dart' show DesignTokens;
import 'account_icon.dart';
import 'account_mode_icon.dart' show AccountMode, accountModeOf;
import 'account_switcher_sheet.dart'
    show showAccountAddSheet, showAccountEditSheet;
import 'popup_menu.dart';
import 'top_bar_action.dart';

/// The bare account glyph in Home's header. Tapping it opens the same
/// [AppPopupMenu] card and animation as the 3-dots overflow menu.
///
/// Every glyph comes from the selected account's persisted `iconType` /
/// `iconValue` — there is no second hard-coded mapping that could disagree
/// with the picker. "All Accounts" is the only synthetic selection and uses
/// the reserved bank glyph.
class AccountPickerButton extends StatelessWidget {
  const AccountPickerButton({
    super.key,
    required this.store,
    this.ledgerId,
    this.onSelected,
    this.semanticKey,
    this.keyed = false,
    this.height = TopBarTokens.actionTap,
  });

  final ExpenseStore store;

  /// With [onSelected], the account a screen shows for itself: the menu lists
  /// only accounts and picking one leaves Home's selection alone.
  final String? ledgerId;
  final ValueChanged<String>? onSelected;

  /// Key for the expanded copy; the faded collapsed copy stays unkeyed.
  final Key? semanticKey;

  /// Adds the stable `account-mode-*` test keys to the expanded glyph.
  final bool keyed;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final selection = store.accountSelection;
    final shown = onSelected == null ? selection.ledgerId : ledgerId;
    final isAll = onSelected == null && selection.isAll;
    final Ledger? ledger = isAll ? null : store.ledgerOf(shown!);
    final mode = isAll ? AccountMode.all : accountModeOf(shown);
    final glyphKey = keyed && mode != null
        ? Key('account-mode-${mode.name}')
        : null;
    final Widget glyph = isAll
        ? AccountIcon.all(
            key: glyphKey,
            size: TopBarTokens.actionIcon,
            color: colors.textPrimary,
          )
        : AccountIcon.forLedger(
            ledger!,
            key: glyphKey,
            size: TopBarTokens.actionIcon,
            color: colors.textPrimary,
          );

    return AppPopupMenu(
      buttonBuilder: (ctx, open, toggle) => Semantics(
        key: semanticKey,
        button: true,
        label: 'Switch account',
        child: TopBarAction(
          iconWidget: glyph,
          onPressed: toggle,
          open: open,
          height: height,
        ),
      ),
      items: _items(context, store, colors, isAll, ledger),
    );
  }

  List<PopupItem> _items(
    BuildContext context,
    ExpenseStore store,
    AppColors colors,
    bool isAll,
    Ledger? activeLedger,
  ) {
    bool selected(Ledger ledger) => !isAll && ledger.id == activeLedger?.id;

    // The chosen row is one colour, icon and label.
    Widget iconFor(Ledger ledger) => AccountIcon.forLedger(
      ledger,
      size: DesignTokens.menuIcon,
      color: selected(ledger) ? colors.accent : colors.textSecondary,
    );

    final onSelected = this.onSelected;
    if (onSelected != null) {
      return [
        for (final ledger in store.ledgers())
          PopupItem(
            itemKey: ValueKey('account-${ledger.id}'),
            iconWidget: iconFor(ledger),
            label: ledger.name,
            selected: selected(ledger),
            onTap: () => onSelected(ledger.id),
          ),
      ];
    }

    return [
      PopupItem(
        itemKey: const Key('account-all'),
        iconWidget: AccountIcon.all(
          size: DesignTokens.menuIcon,
          color: isAll ? colors.accent : colors.textSecondary,
        ),
        label: 'All Accounts',
        selected: isAll,
        onTap: () => unawaited(store.selectAllAccounts()),
      ),
      for (final ledger in store.ledgers())
        PopupItem(
          itemKey: ValueKey('account-${ledger.id}'),
          iconWidget: iconFor(ledger),
          label: ledger.name,
          selected: selected(ledger),
          onTap: () => unawaited(store.setCurrentLedger(ledger.id)),
          onLongPress: () =>
              unawaited(showAccountEditSheet(context, store, ledger)),
        ),
      PopupItem(
        itemKey: const Key('account-add'),
        icon: AppIcons.add,
        label: 'Add account',
        dividerBefore: true,
        onTap: () => unawaited(showAccountAddSheet(context, store)),
      ),
    ];
  }
}

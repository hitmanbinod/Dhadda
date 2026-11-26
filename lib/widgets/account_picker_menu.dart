import 'dart:async';

import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart' show Sizes, Spacing;
import '../theme/tokens.g.dart' show DesignTokens;
import 'account_icon.dart';
import 'account_mode_icon.dart' show AccountMode, accountModeOf;
import 'account_switcher_sheet.dart'
    show showAccountAddSheet, showAccountEditSheet;
import 'popup_menu.dart';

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
    this.semanticKey,
    this.keyed = false,
    this.tapSize = Spacing.tapCompact,
  });

  final ExpenseStore store;

  /// Key for the expanded copy; the faded collapsed copy stays unkeyed.
  final Key? semanticKey;

  /// Adds the stable `account-mode-*` test keys to the expanded glyph.
  final bool keyed;
  final double tapSize;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final selection = store.accountSelection;
    final isAll = selection.isAll;
    final Ledger? ledger = isAll ? null : store.ledgerOf(selection.ledgerId!);
    final mode = isAll ? AccountMode.all : accountModeOf(selection.ledgerId);
    final glyphKey =
        keyed && mode != null ? Key('account-mode-${mode.name}') : null;
    final Widget glyph = isAll
        ? AccountIcon.all(
            key: glyphKey,
            size: Sizes.accountIcon,
            color: colors.accent,
          )
        : AccountIcon.forLedger(
            ledger!,
            key: glyphKey,
            size: Sizes.accountIcon,
            color: colors.accent,
          );

    return AppPopupMenu(
      buttonBuilder: (ctx, open, toggle) => Semantics(
        key: semanticKey,
        button: true,
        label: 'Switch account',
        child: SizedBox(
          width: tapSize,
          height: tapSize,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(tapSize / 2),
              onTap: toggle,
              child: Center(child: glyph),
            ),
          ),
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
    bool selected(Ledger ledger) =>
        !isAll && ledger.id == activeLedger?.id;

    Widget iconFor(Ledger ledger, bool selected) => AccountIcon.forLedger(
          ledger,
          size: DesignTokens.menuIcon,
          color: selected ? colors.accent : colors.textSecondary,
        );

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
          iconWidget: iconFor(ledger, selected(ledger)),
          label: ledger.name,
          selected: selected(ledger),
          onTap: () => unawaited(store.setCurrentLedger(ledger.id)),
          onLongPress: () =>
              unawaited(showAccountEditSheet(context, store, ledger)),
        ),
      PopupItem(
        itemKey: const Key('account-add'),
        icon: Icons.add,
        label: 'Add account',
        dividerBefore: true,
        onTap: () => unawaited(showAccountAddSheet(context, store)),
      ),
    ];
  }
}

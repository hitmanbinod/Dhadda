import 'package:flutter/material.dart';

import '../screens/accounts_screen.dart';
import '../store.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';

/// Bottom-sheet account switcher opened from the bank icon on Home.
class AccountSwitcherSheet extends StatelessWidget {
  const AccountSwitcherSheet({
    super.key,
    required this.store,
    required this.currentId,
  });

  final ExpenseStore store;
  final String? currentId;

  static Future<String?> show(
    BuildContext context,
    ExpenseStore store,
    String? currentId,
  ) {
    final colors = AppColors.of(context);
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(DesignTokens.accountSheetRadius),
        ),
      ),
      builder: (context) => SafeArea(
        child: AccountSwitcherSheet(store: store, currentId: currentId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final accounts = store.activeAccounts;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        DesignTokens.accountSheetHorizontalPadding,
        DesignTokens.accountSheetTopPadding,
        DesignTokens.accountSheetHorizontalPadding,
        DesignTokens.accountSheetBottomPadding,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: DesignTokens.accountSheetHandleWidth,
              height: DesignTokens.accountSheetHandleHeight,
              decoration: BoxDecoration(
                color: colors.textSecondary.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(
                  DesignTokens.accountSheetHandleHeight / 2,
                ),
              ),
            ),
          ),
          const SizedBox(height: Spacing.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.sm),
            child: Text('Accounts', style: AppType.title),
          ),
          const SizedBox(height: Spacing.sm),
          for (final account in accounts)
            _row(
              colors: colors,
              label: account.name,
              color: account.color == 0 ? colors.textSecondary : Color(account.color),
              selected: currentId == account.id,
              onTap: () => Navigator.of(context).pop(account.id),
            ),
          _row(
            colors: colors,
            label: 'Add account',
            color: colors.textSecondary,
            icon: Icons.add,
            selected: false,
            onTap: () {
              final navigator = Navigator.of(context);
              navigator.pop();
              navigator.push(
                MaterialPageRoute(builder: (_) => const AccountsScreen()),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _row({
    required AppColors colors,
    required String label,
    required Color color,
    required bool selected,
    required VoidCallback onTap,
    IconData icon = Icons.account_balance_outlined,
  }) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: Radii.iconRadius,
        child: SizedBox(
          height: DesignTokens.accountSheetRowHeight,
          child: Row(
            children: [
              Icon(icon, size: DesignTokens.accountSheetIcon, color: color),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.body.copyWith(color: colors.textPrimary),
                ),
              ),
              if (selected)
                Icon(
                  Icons.check,
                  size: DesignTokens.accountSheetCheck,
                  color: colors.accent,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
